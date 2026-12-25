import PropertyBased
@testable import PropertyLawKit
import Testing

/// Fails in its first trial, and reports only the trials that passed before it.
private struct FailsBeforeCountingBackend: PropertyBackend {
    let identifier = "fails-before-counting"

    func check<Input: Sendable>(
        trials _: Int,
        seed: Seed?,
        sample: @Sendable (inout Xoshiro) -> Input,
        property _: @Sendable (Input) async throws -> Bool
    ) -> BackendCheckResult<Input> {
        var generator = seed?.makeXoshiro() ?? Xoshiro()
        let start = Seed(xoshiro: generator)
        return .failed(trialsRun: 0, initialSeed: start, failingInput: sample(&generator), thrownError: nil)
    }
}

/// The report on a law that ran no trials (issue #165). It called the failure
/// "this pass", and offered a seed that no trial had used.
@Suite("The report on a law that never ran")
struct UnrunLawReportTests {
    private static let chosen = Seed(stateA: 1, stateB: 2, stateC: 3, stateD: 4)

    @Test("doesn't mention a pass or a seed", arguments: [nil, chosen], [
        EqualValuePairing.independent, .everyPairOfDraws,
    ])
    func aRefusedBudget(seed: Seed?, pairing: EqualValuePairing) async throws {
        var options = LawCheckOptions(budget: .custom(trials: 0), enforcement: .strict, seed: seed)
        options.equalValuePairing = pairing
        do {
            try await checkHashablePropertyLaws(using: Gen<Int>.int(in: 0 ... 9), options: options)
            Issue.record("a budget of 0 trials should be refused")
        } catch let violation as PropertyLawViolation {
            #expect(violation.results.contains { $0.applications == 0 }, "a conditional law is among them")
            for result in violation.results {
                let name = result.protocolLaw
                #expect(ViolationFormatter.format(result) == """
                    ✗ \(name)  [\(result.tier.rawValue.capitalized), 0 trials]
                      Counterexample: the budget asks for 0 trials, so this law was not checked; a budget needs \
                    at least one trial
                      (Empirical evidence, not a proof.)
                    """)
            }
        }
    }

    @Test("doesn't mention a seed when the law was skipped")
    func aSkippedLaw() async throws {
        let results = try await checkEquatablePropertyLaws(
            using: Gen<Int>.int(in: 0 ... 9),
            options: LawCheckOptions(suppressions: [.skip(.equatable(.transitivity), reason: "too slow")])
        )
        let skipped = try #require(results.first { $0.protocolLaw == "Equatable.transitivity" })
        let report = ViolationFormatter.format(skipped)
        #expect(report.contains("Suppressed: too slow"))
        #expect(!report.contains("Replay with seed"), "\(report)")
        #expect(!report.contains("Applied:"), "\(report)")
    }

    /// The merged result counts the other carriers' trials.
    @Test("doesn't mention a pass or a seed when it ran on the other carriers")
    func refusedOnOneCarrier() async throws {
        do {
            try await checkEveryCarrier(of: Every.elements("n", in: [10, 20, 0])) { trials, options in
                var options = options
                options.budget = .custom(trials: trials)
                return try await checkEquatablePropertyLaws(using: Gen<Int>.int(in: 0 ... 9), options: options)
            }
            Issue.record("a budget of 0 trials should be refused")
        } catch let violation as PropertyLawViolation {
            let refused = try #require(violation.results.first { $0.protocolLaw == "Equatable.transitivity" })
            #expect(refused.trials == 30)
            let report = ViolationFormatter.format(refused)
            #expect(report.contains("n=0 — the budget asks for 0 trials"), "\(report)")
            #expect(!report.contains("Replay with seed"), "\(report)")
            #expect(!report.contains("Applied:"), "\(report)")
        }
    }

    /// Whether the failing trial counts isn't written down, so a backend may say 0.
    @Test("still gives the seed of a failure that a backend reports with 0 trials")
    func aFailureInTheFirstTrial() async {
        let result = await runUnaryLaw(
            "Spike.unary", generator: Gen<Int>.int(in: 0 ... 9),
            options: LawCheckOptions(seed: Self.chosen, backend: FailsBeforeCountingBackend()),
            property: { _ in false }, formatCounterexample: { sample, _ in "\(sample)" }
        )
        #expect(result.trials == 0)
        let report = ViolationFormatter.format(result)
        #expect(report.contains("Replay with seed: \(Self.chosen)"), "\(report)")
    }

    /// It ran no cases either, but because there were none. Its pass did test nothing.
    @Test("still says so when a walk had no cases")
    func anEmptyWalk() async throws {
        let results = try await checkEquatablePropertyLaws(overEvery: Every.elements("value", in: [Int]()))
        let transitivity = try #require(results.first { $0.protocolLaw == "Equatable.transitivity" })
        let report = ViolationFormatter.format(transitivity)
        #expect(report.contains("so this pass tested nothing"), "\(report)")
        #expect(report.contains("Deterministic walk"), "\(report)")
    }
}
