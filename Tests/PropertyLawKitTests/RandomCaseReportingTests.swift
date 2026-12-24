@testable import PropertyLawKit
import Testing

/// What a result says when its cases, or its carriers' inputs, were drawn at
/// random (issue #172). It read like a walk's: "Deterministic walk", and no seed,
/// so the run that found a failure could not be repeated from its report.
@Suite("Reports on randomly drawn cases")
struct RandomCaseReportingTests {

    /// The seed a report tells its reader to replay with.
    private func printedSeed(in report: String) throws -> Seed {
        let line = try #require(report.split(separator: "\n").first { $0.contains("Replay with seed: ") })
        let text = try #require(line.components(separatedBy: "Replay with seed: ").last)
        return try #require(Seed(base64: text))
    }

    private func failure(of run: () async throws -> [CheckResult]) async throws -> CheckResult {
        do {
            _ = try await run()
        } catch let violation as PropertyLawViolation {
            return try #require(violation.results.first)
        }
        throw NothingFailed()
    }

    private struct NothingFailed: Error {}

    // MARK: - Cases drawn from a space

    @Test("the seed a sampled failure prints finds the same failure again")
    func aSampledFailurePrintsTheSeedThatReplaysIt() async throws {
        func run(_ seed: Seed?) async throws -> CheckResult {
            try await failure {
                try await checkSampledCases(
                    of: Every.elements("quantity", in: 0 ..< 1_000),
                    law: "Order.fitsTheBox",
                    options: LawCheckOptions(seed: seed)
                ) { $0 < 900 }
            }
        }
        let first = try await run(nil)
        let report = ViolationFormatter.format(first)
        #expect(!report.contains("Deterministic walk"), "\(report)")
        let replayed = try await run(printedSeed(in: report))
        #expect(replayed.trials == first.trials)
        #expect(replayed.shrunkFrom == first.shrunkFrom)
        #expect(replayed.counterexample == first.counterexample)
    }

    /// One, two and three values take three paths through the builders.
    @Test("a sampled law of any arity counts draws, not a position in a walk", arguments: 1 ... 3)
    func aSampledFailureCountsDraws(arity: Int) async {
        let space = InputSource.sampledFromSpace(Every.elements("value", in: [7, 8]))
        let options = LawCheckOptions(budget: .sanity)
        let result: CheckResult
        switch arity {
        case 1:
            result = await runUnaryLaw(
                "Spike.neverHolds", source: space, options: options,
                property: { (_: Int) in false }, formatCounterexample: { _, _ in "" }
            )

        case 2:
            result = await runBinaryLaw(
                "Spike.neverHolds", source: space, options: options,
                property: { (_: Int, _: Int) in false }, formatCounterexample: { _, _, _ in "" }
            )

        default:
            result = await runTernaryLaw(
                "Spike.neverHolds", source: space, options: options,
                property: { (_: Int, _: Int, _: Int) in false }, formatCounterexample: { _, _, _, _ in "" }
            )
        }
        let report = ViolationFormatter.format(result)
        let size = [2, 4, 8][arity - 1]
        #expect(report.contains("[Strict, 1 trials, 1 of \(size) cases drawn]"), "\(report)")
        #expect(report.contains("Replay with seed: \(result.seed)"), "\(report)")
    }

    @Test("a refused budget doesn't call a sampled check a walk")
    func aRefusedSampleIsNotAWalk() async throws {
        let refused = try await failure {
            try await checkSampledCases(
                of: Every.elements("value", in: [1, 2, 3]),
                law: "Spike.neverRuns",
                options: LawCheckOptions(budget: .custom(trials: 0))
            ) { _ in true }
        }
        let report = ViolationFormatter.format(refused)
        #expect(!report.contains("Deterministic walk"), "\(report)")
        #expect(!report.contains("failed at case"), "\(report)")
    }

    // MARK: - A law that never applied

    private func vacuousReport(drawnFrom values: [Int], trials: Int) async throws -> String {
        var results: [CheckResult] = []
        _ = try await recordedWarnings {
            results = try await checkComparatorDiscriminates(
                sampling: Every.elements("only", in: values),
                by: { $0 < $1 },
                distinct: { _, _ in false },
                options: LawCheckOptions(budget: .custom(trials: trials), seed: RareAntecedentTests.mixedSeed(1))
            )
        }
        return ViolationFormatter.format(try #require(results.first))
    }

    /// Drawing every case settles the question as a walk does, but the count of
    /// draws is not a count of cases, and nothing was walked.
    @Test("a law that never applied, after every case was drawn, blames the carrier and claims no walk")
    func vacuousAfterDrawingEveryCase() async throws {
        let report = try await vacuousReport(drawnFrom: [42], trials: 50)
        #expect(!report.contains("walk"), "\(report)")
        #expect(report.contains("none of the 1 cases contains"), "\(report)")
        #expect(report.contains("50 draws reached all of them"), "\(report)")
        #expect(report.contains("no budget will help"), "\(report)")
        #expect(report.contains("Replay with seed: "), "\(report)")
    }

    @Test("a law that never applied, with cases left undrawn, blames the draws")
    func vacuousWithCasesLeft() async throws {
        let report = try await vacuousReport(drawnFrom: Array(0 ..< 1_000), trials: 50)
        #expect(!report.contains("walk"), "\(report)")
        #expect(report.contains("across 50 trials the generator never produced"), "\(report)")
    }

    // MARK: - Carriers walked, inputs drawn

    /// Each carrier has a seed of its own here, as it does when the options give
    /// none. The first carrier passes, so its seed finds nothing.
    @Test("a carrier walk prints the failing carrier's own seed")
    func aCarrierWalkPrintsTheFailingCarriersSeed() async throws {
        func run(_ bounds: [Int], seed: @escaping @Sendable (Int) -> Seed) async throws -> CheckResult {
            try await failure {
                try await checkEveryCarrier(of: Every.elements("bound", in: bounds)) { bound, options in
                    var own = options
                    own.seed = seed(bound)
                    let result = await runUnaryLaw(
                        "Spike.staysSmall",
                        generator: Gen<Int>.int(in: 0 ..< bound),
                        options: own,
                        property: { $0 < 900 },
                        formatCounterexample: { value, _ in "\(value)" }
                    )
                    return [result]
                }
            }
        }
        let first = try await run([10, 1_000]) { RareAntecedentTests.mixedSeed(UInt64($0)) }
        let report = ViolationFormatter.format(first)
        #expect(report.contains("failed at case 2 of 2"), "the carriers were walked: \(report)")
        #expect(!report.contains("Deterministic walk"), "\(report)")

        let seed = try printedSeed(in: report)
        #expect(seed == RareAntecedentTests.mixedSeed(1_000))
        let replayed = try await run([1_000]) { _ in seed }
        #expect(replayed.counterexample == first.counterexample)
    }

    /// The control: nothing here is random, so a seed would replay nothing.
    @Test("a carrier walk whose laws are walked too still offers no seed")
    func aCarrierWalkOfWalksOffersNoSeed() async throws {
        let result = try await failure {
            try await checkEveryCarrier(of: Every.elements("bound", in: [1, 5])) { bound, options in
                try await checkEveryCase(
                    of: Every.elements("value", in: 0 ..< bound), law: "Spike.staysSmall", options: options
                ) { $0 < 3 }
            }
        }
        let report = ViolationFormatter.format(result)
        #expect(report.contains("Deterministic walk"), "\(report)")
        #expect(!report.contains("Replay with seed"), "\(report)")
    }
}
