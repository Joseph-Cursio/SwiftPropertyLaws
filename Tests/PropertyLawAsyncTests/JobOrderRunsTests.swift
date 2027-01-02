import PropertyBased
@testable import PropertyLawAsync
import PropertyLawKit
import Testing

/// Which orders `withJobOrders` tries, and when it stops.
struct JobOrderRunsTests {
    private struct Refused: Error {}

    @Test(arguments: [ThreadingModel.splitAtHops, .singleThreaded])
    func itTriesTheDefaultOrderAndThenEachSeed(_ threading: ThreadingModel) async throws {
        let log = RunOrderLog()
        let calls = Tally()
        try await RunOrderLog.$current.withValue(log) {
            try await withJobOrders(seeds: 3, threading: threading) { _ in calls.add() }
        }
        #expect(log.orders == [.fifo, .seeded(1), .seeded(2), .seeded(3)])
        #expect(log.threadingModels == Array(repeating: threading, count: 4))
        #expect(calls.total == 4)
    }

    @Test func itTries200SeedsUnlessToldOtherwise() async throws {
        let log = RunOrderLog()
        try await RunOrderLog.$current.withValue(log) {
            try await withJobOrders { _ in }
        }
        #expect(log.orders.count == 201)
        #expect(log.threadingModels.allSatisfy { $0 == .splitAtHops })
    }

    @Test func noSeedsLeaveTheDefaultOrder() async throws {
        let log = RunOrderLog()
        try await RunOrderLog.$current.withValue(log) {
            try await withJobOrders(seeds: 0) { _ in }
        }
        #expect(log.orders == [.fifo])
    }

    @Test func itStopsAtTheFirstOrderThatFails() async {
        let calls = Tally()
        let ended = await OwnTestOutcome {
            try await withJobOrders { _ in
                if calls.add() == 3 { throw Refused() }
            }
        }
        #expect(calls.total == 3)
        #expect(ended.seed == 2)
        #expect(ended.message?.contains("It passed in the default order and 1 other.") == true)
    }

    /// A trap would end the whole test process.
    @Test func aNegativeNumberOfSeedsIsRefused() async {
        let calls = Tally()
        let ended = await OwnTestOutcome {
            try await withJobOrders(seeds: -1) { _ in calls.add() }
        }
        #expect(ended.message == "withJobOrders can't try a negative number of seeds (-1).")
        #expect(calls.total == 0)
    }

    @Test(arguments: [ThreadingModel.splitAtHops, .singleThreaded])
    func aReplayTriesItsSeedAlone(_ threading: ThreadingModel) async throws {
        let log = RunOrderLog()
        try await RunOrderLog.$current.withValue(log) {
            try await withJobOrders(replaying: 17, threading: threading) { _ in }
        }
        #expect(log.orders == [.seeded(17)])
        #expect(log.threadingModels == [threading])
    }

    /// The default order passes, a seed fails, and that seed alone fails in the
    /// same way again.
    @Test(arguments: [ThreadingModel.splitAtHops, .singleThreaded])
    func theSeedInTheMessageFailsAgain(_ threading: ThreadingModel) async throws {
        let first = await OwnTestOutcome {
            try await withJobOrders(threading: threading) { _ in
                let last = await LastWriter.race()
                #expect(last == 2)
            }
        }
        let seed = try #require(first.seed)
        #expect(first.issues.count == 1)
        let again = await OwnTestOutcome {
            try await withJobOrders(replaying: seed, threading: threading) { _ in
                let last = await LastWriter.race()
                #expect(last == 2)
            }
        }
        #expect(again.seed == seed)
        #expect(again.issues.count == 1)
        #expect(again.message?.hasPrefix("This test fails when its tasks run in the order of seed \(seed).\n") == true)
    }

    @Test func anHourOnTheClockTakesNoTime() async throws {
        let start = ContinuousClock.now
        try await withJobOrders(seeds: 20) { clock in
            let before = clock.now
            try await clock.sleep(for: .seconds(3_600))
            #expect(before.duration(to: clock.now) == .seconds(3_600))
        }
        #expect(ContinuousClock.now - start < patience)
    }

    // MARK: Where it can't run

    private static let nested = "withJobOrders can't run inside another withJobOrders or the code of a law check, "
        + "nor can a law check that simulates time run inside withJobOrders. Put one call of withJobOrders around the "
        + "whole test, and law checks in tests of their own."

    @Test func aCallInsideAnotherIsRefusedInItsOwnWords() async {
        let ended = await OwnTestOutcome {
            try await withJobOrders { _ in
                try await withJobOrders { _ in }
            }
        }
        #expect(ended.message == Self.nested)
    }

    /// The inner body never ran, so the test must not pass.
    @Test func aRefusalThatTheBodyHidesStillCounts() async {
        let ended = await OwnTestOutcome {
            try await withJobOrders { _ in
                try? await withJobOrders { _ in }
            }
        }
        #expect(ended.message == Self.nested)
    }

    /// The check itself says that every law is broken.
    @Test func aLawCheckInsideIsRefusedInItsOwnWords() async {
        let ended = await OwnTestOutcome {
            try await withJobOrders { _ in
                try await checkAsyncLifetimePropertyLaws(
                    for: [Int].self, using: Gen<Int>.int(in: 0 ... 9).array(of: 1 ... 3)
                ) { source, _ in source.map { $0 + 1 } }
            }
        }
        #expect(ended.message == Self.nested)
    }

    /// Against a slot of the test's own, so that no other test is disturbed.
    @Test func aHookThatIsAlreadyThereIsNamed() async {
        let slot = UnsafeMutablePointer<GlobalEnqueueHook.Hook?>.allocate(capacity: 1)
        slot.initialize { job, original in original(job) }
        defer { slot.deallocate() }
        let taken = GlobalEnqueueHook(slot: slot)
        let ended = await OwnTestOutcome {
            try await JobOrderRuns(threading: .splitAtHops, allowsUnfinishedTasks: false, hook: taken) { _ in }
                .tryOrders(seeds: 1)
        }
        #expect(ended.message?.hasPrefix("withJobOrders can't run while something else decides") == true)
    }

    @Test func aRuntimeWithoutTheHookIsNamed() async {
        let missing = GlobalEnqueueHook(slot: nil)
        let ended = await OwnTestOutcome {
            try await JobOrderRuns(threading: .splitAtHops, allowsUnfinishedTasks: false, hook: missing) { _ in }
                .tryOrders(seeds: 1)
        }
        #expect(ended.message?.hasPrefix("withJobOrders doesn't work with this Swift runtime") == true)
    }

    /// Every test has its own threads, queues and seeds, so tests that run at
    /// the same time find the same seeds as one that runs alone.
    @Test func testsAtTheSameTimeDoNotDisturbEachOther() async {
        let seeds = await withTaskGroup(of: UInt64?.self) { group in
            for _ in 0 ..< 12 {
                group.addTask {
                    await OwnTestOutcome {
                        try await withJobOrders { clock in
                            let last = await LastWriter.race()
                            try await clock.sleep(for: .seconds(1))
                            if last != 2 { throw Refused() }
                        }
                    }.seed
                }
            }
            return await group.reduce(into: Set<UInt64?>()) { $0.insert($1) }
        }
        #expect(seeds.count == 1)
        #expect(seeds.contains(nil) == false)
    }

    @MainActor
    @Test func itCanBeCalledFromMainActor() async throws {
        try await withJobOrders(seeds: 5) { clock in
            try await clock.sleep(for: .seconds(1))
            #expect(await LastWriter.race() != 0)
        }
    }
}
