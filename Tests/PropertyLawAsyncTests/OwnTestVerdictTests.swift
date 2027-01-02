import Foundation
@testable import PropertyLawAsync
import Testing

/// What makes an order fail, and what doesn't.
struct OwnTestVerdictTests {
    private struct Broken: Error, CustomStringConvertible {
        let description = "broken"
    }

    /// The allowance that each order had.
    private final class Allowances: @unchecked Sendable {
        private let lock = NSLock()
        private var held: [LeftoverAllowance] = []

        var calls: Int {
            lock.lock()
            defer { lock.unlock() }
            return held.count
        }

        var seen: Set<ObjectIdentifier> {
            lock.lock()
            defer { lock.unlock() }
            return Set(held.map(ObjectIdentifier.init))
        }

        func note(_ allowance: LeftoverAllowance?) {
            lock.lock()
            held += [allowance].compactMap(\.self)
            lock.unlock()
        }
    }

    @Test func anErrorThatTheBodyThrows() async {
        let ended = await OwnTestOutcome {
            try await withJobOrders { _ in throw Broken() }
        }
        #expect(ended.reason == "It threw an error: broken")
        #expect(ended.issues.isEmpty)
    }

    /// `#require` records the failure, and its error adds nothing.
    @Test func aRequirementThatFails() async {
        let ended = await OwnTestOutcome {
            try await withJobOrders { _ in
                let last = await LastWriter.race()
                try #require(last == 2, "the second one wins")
            }
        }
        #expect(ended.seed != nil)
        #expect(ended.reason?.hasPrefix("Expectation failed: ") == true)
        #expect(ended.reason?.contains(": the second one wins at ") == true)
        #expect(ended.reason?.contains("OwnTestVerdictTests.swift:") == true)
        #expect(ended.message?.contains("It also threw") == false)
        #expect(ended.issues.count == 1)
    }

    @Test func anErrorAfterAnExpectationThatFailed() async {
        let ended = await OwnTestOutcome {
            try await withJobOrders { _ in
                let last = await LastWriter.race()
                #expect(last == 2)
                if last != 2 { throw Broken() }
            }
        }
        #expect(ended.reason?.hasPrefix("Expectation failed: ") == true)
        #expect(ended.message?.contains("\n  It also threw an error: broken\n") == true)
    }

    /// The first says most, and the later ones are in the test's own output.
    @Test func theFirstOfSeveralIssues() async {
        let ended = await OwnTestOutcome {
            try await withJobOrders { _ in
                Issue.record("one")
                Issue.record("two")
            }
        }
        #expect(ended.reason?.hasPrefix("one at ") == true)
        #expect(ended.issues.count == 2)
    }

    @Test func aTestThatCanNeverGoOn() async {
        let lot = ParkingLot()
        let ended = await OwnTestOutcome {
            try await withJobOrders { clock in
                try await clock.sleep(for: .milliseconds(300))
                await lot.park()
            }
        }
        lot.open()
        #expect(ended.reason?.hasPrefix("It got stuck, at 0.3 seconds on the clock: ") == true)
    }

    /// The run's own error says why the expectation can't be trusted.
    @Test func workThatLeavesCannotBeJudged() async throws {
        let giveUp = ContinuousClock.now.advanced(by: patience)
        var ended: OwnTestOutcome
        repeat {
            ended = await OwnTestOutcome {
                try await withJobOrders { _ in
                    await pauseOutside()
                    #expect(Bool(false), "after the trip")
                }
            }
        } while ended.reason?.hasPrefix("It got stuck") == true && ContinuousClock.now < giveUp
        #expect(ended.message?.hasPrefix("withJobOrders can't judge this test: ") == true)
        #expect(ended.reason?.hasPrefix("What was seen: one of its tasks was resumed from another thread.") == true)
    }

    // MARK: Tasks left waiting

    @Test func aTaskLeftWaitingFails() async {
        let lot = ParkingLot()
        let ended = await OwnTestOutcome {
            try await withJobOrders { _ in
                Task { await lot.park() }
            }
        }
        lot.open()
        #expect(ended.reason?.hasPrefix("The body returned, but a task that it had started was still waiting.") == true)
    }

    /// All the orders together wait about a second for such a task, and not
    /// 100 ms each, because they share one allowance.
    @Test func aTaskThatIsMeantToWaitPasses() async throws {
        let lot = ParkingLot()
        let allowances = Allowances()
        try await withJobOrders(seeds: 30, allowsUnfinishedTasks: true) { _ in
            allowances.note(LeftoverAllowance.current)
            Task { await lot.park() }
        }
        lot.open()
        #expect(allowances.calls == 31)
        #expect(allowances.seen.count == 1)
    }

    /// The message of a failure may say to pass it.
    @Test func aReplayAllowsSuchATaskToo() async throws {
        let lot = ParkingLot()
        try await withJobOrders(replaying: 3, allowsUnfinishedTasks: true) { _ in
            Task { await lot.park() }
        }
        lot.open()
    }

    /// It is cancelled, as it would be if the test's process ended.
    @Test func aTaskAsleepOnTheClockDoesNotCount() async throws {
        try await withJobOrders(seeds: 5) { clock in
            _ = Task { try await clock.sleep(for: .seconds(60)) }
        }
    }

    /// The sleep's error is not enough to end such a loop, which polls in many
    /// apps. Its task has to be cancelled.
    @Test func aLoopOnTheClockThatEndsWhenCancelledDoesNotCount() async throws {
        try await withJobOrders(seeds: 5) { clock in
            let polls = Tally()
            Task {
                while !Task.isCancelled {
                    try? await clock.sleep(for: .seconds(1))
                    polls.add()
                }
            }
            try await clock.sleep(for: .milliseconds(3_500))
            #expect(polls.total == 3)
        }
    }

    /// It is woken a few times and then left asleep. If its sleep threw at once,
    /// it would never hand the thread back, and the test would hang.
    @Test func aLoopThatIgnoresItsCancellationCounts() async {
        let polls = Tally()
        let ended = await OwnTestOutcome {
            try await withJobOrders(seeds: 0) { clock in
                Task {
                    while true {
                        try? await clock.sleep(for: .seconds(1))
                        polls.add()
                    }
                }
            }
        }
        #expect(ended.reason?.contains("a loop that goes on after it is cancelled") == true)
        #expect(polls.total < 100)
    }
}
