import Gherkin
import PropertyLawAsync
import PropertyLawKit

/// What a scenario about the async laws has set up: an operator, the sources to run it on, the options, and what each
/// check did.
final class AsyncWorld {
    /// The sources the operator is given.
    enum Sources: Sendable {
        /// The same elements in every trial.
        case always([Int])
        /// Random numbers, this many of them.
        case drawn(ClosedRange<Int>)
    }

    /// One check of the operator, with the options that repeat it.
    struct Run {
        let options: LawCheckOptions
        let outcome: KitRun

        /// The text a test that threw would show.
        var report: String {
            PropertyLawViolation(results: outcome.violations).description
        }
    }

    /// How long an operator whose work comes back is run again for, before a deadlock or a pass is believed. It takes
    /// milliseconds unless other tests keep the machine busy.
    private static let patience = Duration.seconds(60)

    private var fixture: OperatorFixture?
    private var sources: Sources?
    var options = LawCheckOptions(budget: .sanity, seed: KitWorld.seed)
    private var runs: [Run] = []
    private(set) var replay: Run?

    /// Gives the scenario its operator. A second would silently replace the first, so it fails.
    func show(_ source: String) throws {
        try expect(fixture == nil, "The scenario already has an operator.")
        fixture = try OperatorFixture.shown(source)
    }

    func read(from sources: Sources) throws {
        try expect(self.sources == nil, "The scenario already says what the sources are.")
        self.sources = sources
    }

    /// Checks the lifetime laws on the operator, once with each of `seeds`.
    func check(seeds: [Seed]) async throws {
        try expect(runs.isEmpty, "The operator was already checked.")
        for seed in seeds {
            var seeded = options
            seeded.seed = seed
            runs.append(try await run(with: seeded))
        }
    }

    /// Repeats the first run that failed, as its report says to: with its seed and environment, and with `scheduling`.
    func replayFirstFailure(scheduling: SchedulingStrategy) async throws {
        let failed = try requireFailure()
        var again = failed.options
        again.scheduling = scheduling
        again.expectedReplayEnvironment = failed.outcome.violations.first?.environment
        replay = try await run(with: again)
    }

    /// Runs the check, and again for as long as it misses the way back of an operator whose work comes back: a law says
    /// deadlock if the operator waits for the work, and passes if it doesn't.
    private func run(with options: LawCheckOptions) async throws -> Run {
        guard let fixture else {
            throw StepFailure("No operator yet: \"Given the operator:\" comes before this.")
        }
        guard let sources else {
            throw StepFailure("Nothing says what the operator's sources are.")
        }
        let giveUp = ContinuousClock.now.advanced(by: Self.patience)
        while true {
            let outcome = await KitRun { try await fixture.check(sources, options) }
            let sawItAll = outcome.violations.count == AsyncLifetimeLaw.allCases.count
                && outcome.violations.allSatisfy { $0.counterexample?.contains("virtual-time deadlock") == false }
            let cameBackLate = fixture.comesBack && !sawItAll
            if !cameBackLate || ContinuousClock.now > giveUp {
                return Run(options: options, outcome: outcome)
            }
        }
    }

    func requireRuns() throws -> [Run] {
        try expect(!runs.isEmpty, "The operator hasn't been checked yet: a When step comes before this.")
        for run in runs {
            try expect(run.outcome.otherError == nil, "A run threw \(run.outcome.thrown ?? "nothing").")
        }
        return runs
    }

    /// The first run that threw for a law.
    func requireFailure() throws -> Run {
        let all = try requireRuns()
        guard let failed = all.first(where: { !$0.outcome.violations.isEmpty }) else {
            throw StepFailure("No run failed, of \(all.count).")
        }
        return failed
    }

    func requireReplay() throws -> KitRun {
        guard let replay else {
            throw StepFailure("Nothing was replayed yet.")
        }
        return replay.outcome
    }
}
