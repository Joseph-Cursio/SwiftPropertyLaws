import Foundation
import PropertyBased
@testable import PropertyLawAsync
import PropertyLawKit
import Testing

/// Appends from any thread; read once the run is over.
private final class HopLog: @unchecked Sendable {
    private let lock = NSLock()
    private var entries: [String] = []

    func add(_ entry: String) {
        lock.lock()
        entries.append(entry)
        lock.unlock()
    }

    var all: [String] {
        lock.lock()
        defer { lock.unlock() }
        return entries
    }
}

/// Two tasks: one logs, crosses a hop to the generic executor and logs again;
/// the other logs once. Only a job boundary at the hop lets the second task's
/// entry fall between the first task's two.
private func aroundAHop(
    order: JobOrder,
    threading: ThreadingModel = .splitAtHops,
    trace: ScheduleTrace? = nil
) async throws -> [String] {
    let log = HopLog()
    try await runInVirtualTime(order: order, threading: threading, trace: trace) { _ in
        await withTaskGroup(of: Void.self) { group in
            group.addTask {
                log.add("before")
                await hopToTheGenericExecutor()
                log.add("after")
            }
            group.addTask {
                log.add("other")
            }
        }
    }
    return log.all
}

/// The same body run with the threading model left at its default, as every
/// caller did before the option existed.
private func aroundAHopByDefault(order: JobOrder, trace: ScheduleTrace) async throws -> [String] {
    let log = HopLog()
    try await runInVirtualTime(order: order, trace: trace) { _ in
        await withTaskGroup(of: Void.self) { group in
            group.addTask {
                log.add("before")
                await hopToTheGenericExecutor()
                log.add("after")
            }
            group.addTask {
                log.add("other")
            }
        }
    }
    return log.all
}

/// `LawCheckOptions.threading`: splitting at hops is the default and runs the
/// jobs it always ran; single-threaded makes hops free. The hop fixture
/// (``HopBeforeTerminationStream``, supabase-swift PR 1428's shape) is caught
/// only with splitting; the planted share race (``RacingShareSequence``), whose
/// window is opened by explicit `Task.yield()`s, is caught under both, so
/// single-threaded runs still find what does not need a parallel thread.
/// Assertions are about verdicts and orders of body-level events, never job
/// counts or literal seeds.
struct ThreadingModelTests {
    private static func options(
        _ run: UInt64,
        _ scheduling: SchedulingStrategy,
        _ threading: ThreadingModel
    ) -> LawCheckOptions {
        LawCheckOptions(
            budget: .sanity,
            seed: Seed(stateA: run, stateB: 1, stateC: 2, stateD: 3),
            scheduling: scheduling,
            threading: threading
        )
    }

    /// The results of the laws that failed on `operation`, keyed by law.
    private static func failures<Output: AsyncSequence & Sendable>(
        _ options: LawCheckOptions,
        _ operation: @escaping @Sendable (LifetimeProbeSource<Int>, LawClock) -> Output
    ) async throws -> [AsyncLifetimeLaw: CheckResult] {
        do {
            try await checkAsyncLifetimePropertyLaws(
                for: [Int].self, using: LifetimeLawResults.samples, options: options, applying: operation
            )
            return [:]
        } catch let violation as PropertyLawViolation {
            var failed: [AsyncLifetimeLaw: CheckResult] = [:]
            for result in violation.results {
                let name = String(result.protocolLaw.dropFirst("AsyncLifetime.".count))
                failed[try #require(AsyncLifetimeLaw(rawValue: name))] = result
            }
            return failed
        }
    }

    private static func hopFixture(
        fixed: Bool,
        _ options: LawCheckOptions
    ) async throws -> [AsyncLifetimeLaw: CheckResult] {
        try await failures(options) { source, _ in HopBeforeTerminationStream.make(over: source, fixed: fixed) }
    }

    private static func shareRace(_ options: LawCheckOptions) async throws -> [AsyncLifetimeLaw: CheckResult] {
        try await failures(options) { source, _ in RacingShareSequence(base: source, fixed: false) }
    }

    private static let releaseLaws: Set<AsyncLifetimeLaw> = [
        .releasesUpstreamWhenConsumerLeaves, .releasesUpstreamWhenSequenceDroppedLast
    ]

    // MARK: - The default is unchanged

    @Test func optionsDefaultToSplittingAtHops() {
        #expect(LawCheckOptions().threading == .splitAtHops)
    }

    /// Leaving the model at its default runs exactly the jobs, in exactly the
    /// order, that `.splitAtHops` runs, under FIFO and under seeds. With the
    /// pins in `SchedulingPinTests` and `ScheduleOrderTests`, which hold the
    /// default to what main ran, this keeps default traces as they were.
    @Test func theDefaultTracesAsSplittingAtHops() async throws {
        for order in [JobOrder.fifo] + (1 ... 8).map(JobOrder.seeded) {
            let byDefault = ScheduleTrace()
            let split = ScheduleTrace()
            let defaultEvents = try await aroundAHopByDefault(order: order, trace: byDefault)
            let splitEvents = try await aroundAHop(order: order, threading: .splitAtHops, trace: split)
            #expect(defaultEvents == splitEvents, "\(order)")
            #expect(byDefault.steps == split.steps, "\(order)")
        }
    }

    // MARK: - What a hop is under each model

    /// Splitting makes the hop a job boundary: some seed runs the other task
    /// there. Single-threaded never does, under any seed.
    @Test func onlySplittingLetsAnotherTaskInAtAHop() async throws {
        var splitOrders: Set<[String]> = []
        var singleOrders: Set<[String]> = []
        for order in [JobOrder.fifo] + (1 ... 40).map(JobOrder.seeded) {
            splitOrders.insert(try await aroundAHop(order: order, threading: .splitAtHops))
            singleOrders.insert(try await aroundAHop(order: order, threading: .singleThreaded))
        }
        #expect(splitOrders.contains(["before", "other", "after"]), "\(splitOrders)")
        #expect(!singleOrders.contains(["before", "other", "after"]), "\(singleOrders)")
        #expect(singleOrders.allSatisfy { $0.count == 3 }, "\(singleOrders)")
    }

    /// Single-threaded keeps every choice that is not a hop: seeds still run
    /// either task first.
    @Test func singleThreadedStillChoosesBetweenTasks() async throws {
        var orders: Set<[String]> = []
        for order in [JobOrder.fifo] + (1 ... 40).map(JobOrder.seeded) {
            orders.insert(try await aroundAHop(order: order, threading: .singleThreaded))
        }
        #expect(orders.contains(["before", "after", "other"]), "\(orders)")
        #expect(orders.contains(["other", "before", "after"]), "\(orders)")
    }

    /// Single-threaded runs replay: the same seed gives the same trace.
    @Test func aSingleThreadedSeedReplays() async throws {
        for seed: UInt64 in 1 ... 5 {
            let first = ScheduleTrace()
            let events = try await aroundAHop(order: .seeded(seed), threading: .singleThreaded, trace: first)
            let again = ScheduleTrace()
            #expect(try await aroundAHop(order: .seeded(seed), threading: .singleThreaded, trace: again) == events)
            #expect(again.steps == first.steps)
        }
    }

    // MARK: - The hop fixture: caught only with splitting

    /// Seeds find the leak with splitting on, and only the release laws report
    /// it. The failing result records no threading model: it is the default.
    @Test func splittingCatchesTheHopFixture() async throws {
        var found = 0
        for run: UInt64 in 1 ... 5 {
            let failed = try await Self.hopFixture(fixed: false, Self.options(run, .seeded, .splitAtHops))
            #expect(Set(failed.keys).isSubset(of: Self.releaseLaws), "run \(run): \(failed)")
            if let result = failed.values.first {
                found += 1
                #expect(result.counterexample?.contains("were never released") == true)
                #expect(result.environment.threading == nil)
            }
        }
        #expect(found > 0, "no seeded run with splitting found the hop fixture's leak")
    }

    /// Single-threaded never opens the window: FIFO and every seed pass.
    @Test func singleThreadedNeverOpensTheHopWindow() async throws {
        let fifo = try await Self.hopFixture(fixed: false, Self.options(1, .fifo, .singleThreaded))
        #expect(fifo.isEmpty, "fifo: \(fifo)")
        for run: UInt64 in 1 ... 10 {
            let failed = try await Self.hopFixture(fixed: false, Self.options(run, .seeded, .singleThreaded))
            #expect(failed.isEmpty, "run \(run): \(failed)")
        }
    }

    /// The fixed twin passes every law under both models, so the fixture's
    /// failures are the race and nothing else.
    @Test(arguments: [ThreadingModel.splitAtHops, .singleThreaded])
    func theFixedTwinPassesUnderEverySeed(threading: ThreadingModel) async throws {
        let fifo = try await Self.hopFixture(fixed: true, Self.options(1, .fifo, threading))
        #expect(fifo.isEmpty, "fifo: \(fifo)")
        for run: UInt64 in 1 ... 5 {
            let failed = try await Self.hopFixture(fixed: true, Self.options(run, .seeded, threading))
            #expect(failed.isEmpty, "run \(run): \(failed)")
        }
    }

    // MARK: - Positive control: single-threaded still detects

    /// The planted share race opens its window with explicit `Task.yield()`s,
    /// which are scheduling points under both models. Seeds find it
    /// single-threaded too, so that model detects races rather than only
    /// being quiet; FIFO still passes it.
    @Test func singleThreadedStillCatchesTheYieldRace() async throws {
        let fifo = try await Self.shareRace(Self.options(1, .fifo, .singleThreaded))
        #expect(fifo.isEmpty, "fifo: \(fifo)")
        var found: CheckResult?
        for run: UInt64 in 1 ... 20 {
            let failed = try await Self.shareRace(Self.options(run, .seeded, .singleThreaded))
            #expect(Set(failed.keys).isSubset(of: [.releasesUpstreamWhenSequenceDroppedLast]), "run \(run): \(failed)")
            if let result = failed[.releasesUpstreamWhenSequenceDroppedLast] {
                found = result
                break
            }
        }
        let result = try #require(found, "no seeded single-threaded run in 1...20 found the planted share race")
        #expect(result.environment.threading == "single-threaded")
        #expect(result.environment.scheduling == "seeded/1")
    }

    /// A single-threaded failure replays from its own fingerprint, and the same
    /// fingerprint is refused with splitting, which would run different jobs.
    @Test func aSingleThreadedFingerprintPinsTheModel() async throws {
        var run: UInt64?
        var first: CheckResult?
        for candidate: UInt64 in 1 ... 20 {
            if let result = try await Self.shareRace(Self.options(candidate, .seeded, .singleThreaded))[
                .releasesUpstreamWhenSequenceDroppedLast
            ] {
                run = candidate
                first = result
                break
            }
        }
        let failing = try #require(run)
        let result = try #require(first)
        var replay = Self.options(failing, .seeded, .singleThreaded)
        replay.expectedReplayEnvironment = result.environment
        let again = try await Self.shareRace(replay)[.releasesUpstreamWhenSequenceDroppedLast]
        #expect(again?.counterexample == result.counterexample)
        #expect(again?.trials == result.trials)
        var split = Self.options(failing, .seeded, .splitAtHops)
        split.expectedReplayEnvironment = result.environment
        await #expect(throws: ReplayEnvironmentMismatch.self) {
            _ = try await Self.shareRace(split)
        }
    }

    // MARK: - Every run gets the model

    /// Every run of both virtual-time suites is given the suite's model.
    @Test(arguments: [ThreadingModel.splitAtHops, .singleThreaded])
    func everyRunGetsTheSuitesModel(threading: ThreadingModel) async throws {
        let lifetime = RunOrderLog()
        try await RunOrderLog.$current.withValue(lifetime) {
            _ = try await checkAsyncLifetimePropertyLaws(
                for: [Int].self,
                using: LifetimeLawResults.samples,
                options: Self.options(1, .seeded, threading)
            ) { source, _ in source }
        }
        let timed = RunOrderLog()
        try await RunOrderLog.$current.withValue(timed) {
            _ = try await checkTimedAsyncSequencePropertyLaws(
                for: [Int].self,
                using: LifetimeLawResults.samples,
                options: Self.options(1, .seeded, threading)
            )
        }
        for log in [lifetime, timed] {
            #expect(!log.threadingModels.isEmpty)
            #expect(log.threadingModels.allSatisfy { $0 == threading }, "\(threading)")
        }
    }
}
