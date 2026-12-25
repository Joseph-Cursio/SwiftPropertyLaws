@testable import PropertyLawKit
import Testing

/// What `checkEveryCarrier` reports when a later carrier fails (issue #173). Only
/// the counterexample and seed came from that carrier; its tier and shrinking,
/// and any expected violation, were lost behind the first carrier's.
@Suite("Merging one law's results across carriers")
struct MergedCarrierResultsTests {

    private static let first = RareAntecedentTests.mixedSeed(1)
    private static let second = RareAntecedentTests.mixedSeed(2)

    private func result(
        _ outcome: CheckResult.Outcome, tier: StrictnessTier = .strict, trials: Int = 10, seed: Seed = first
    ) -> CheckResult {
        CheckResult(
            protocolLaw: "Spike.law", tier: tier, trials: trials, seed: seed, environment: .current, outcome: outcome
        )
    }

    /// Each array is what the suite returned for one carrier: `c=1`, `c=2`, …
    private func merge(_ carriers: [CheckResult]...) throws -> CheckResult {
        var merged = MergedCarrierResults(spaceSize: carriers.count)
        for (index, results) in carriers.enumerated() {
            merged.absorb(results, carrier: "c=\(index + 1)")
        }
        let assembled = merged.assembled()
        #expect(assembled.count == 1)
        return try #require(assembled.first)
    }

    // MARK: - Whose failure it is

    /// Two places can't show three in a row, so transitivity never applies and
    /// only warns. It threw when a carrier that passed had come first.
    @Test("a failure that only warns does so whatever the order of the carriers", arguments: [[3, 2], [2, 3]])
    func aWarningStaysAWarning(lengths: [Int]) async throws {
        var results: [CheckResult] = []
        let warnings = try await recordedWarnings {
            results = try await checkEveryCarrier(of: Every.elements("length", in: lengths)) { length, options in
                try await checkStrictWeakOrderingLaws(
                    overEvery: Every.elements("place", in: 0 ..< length), by: <, options: options
                )
            }
        }
        // A set: the suite warns once itself, and the walk once more.
        #expect(Set(lawsReported(in: warnings)) == ["StrictWeakOrdering.transitivity"])
        let transitivity = try #require(results.first { $0.protocolLaw == "StrictWeakOrdering.transitivity" })
        #expect(transitivity.tier == .conventional)
        #expect(transitivity.counterexample?.hasPrefix("length=2 — vacuous") == true)
    }

    @Test("a later carrier's failure keeps what that carrier's run found")
    func aLaterFailureIsReportedWhole() throws {
        var failure = result(.failed(counterexample: "7"), tier: .heuristic, seed: Self.second)
        failure.shrunkFrom = "70"
        failure.shrinkSteps = 3
        failure.environment = Environment(
            swiftVersion: "another", backendIdentity: "another", generatorSchemaHash: "another"
        )
        let merged = try merge([result(.passed)], [failure])
        #expect(merged.outcome == .failed(counterexample: "c=2 — 7"))
        #expect(merged.tier == .heuristic)
        #expect(merged.seed == Self.second)
        #expect(merged.shrunkFrom == "70")
        #expect(merged.shrinkSteps == 3)
        #expect(merged.environment == failure.environment)
        #expect(merged.environment != result(.passed).environment)
    }

    /// The case issue #172 is about, with a first carrier that drew nothing.
    @Test("a drawn failure after a walked pass still prints its seed")
    func aDrawnFailureAfterAWalkedPassPrintsItsSeed() throws {
        var walked = result(.passed)
        walked.coverage = SpaceCoverage(casesRun: 10, spaceSize: 10)
        let merged = try merge([walked], [result(.failed(counterexample: "7"), seed: Self.second)])
        let report = ViolationFormatter.format(merged)
        #expect(report.contains("Replay with seed: \(Self.second)"), "\(report)")
        #expect(!report.contains("Deterministic walk"), "\(report)")
    }

    /// The walk goes on past a warning, and a suite that catches a violation can
    /// hand over two failures of one law for the same carrier. Hidden either way,
    /// a Strict failure would never be thrown.
    @Test(
        "a milder failure doesn't hide a stricter one of the same law",
        arguments: [(StrictnessTier.strict, StrictnessTier.conventional), (.conventional, .heuristic)], [true, false]
    )
    func theStrictestFailureWins(tiers: (stricter: StrictnessTier, milder: StrictnessTier), milderFirst: Bool) throws {
        let milder = result(.failed(counterexample: "8"), tier: tiers.milder)
        let stricter = result(.failed(counterexample: "7"), tier: tiers.stricter)
        let merged = try merge([result(.passed)], milderFirst ? [milder, stricter] : [stricter, milder])
        #expect(merged.tier == tiers.stricter)
        #expect(merged.outcome == .failed(counterexample: "c=2 — 7"))
    }

    @Test("of two equal failures, the first is reported")
    func theFirstOfEqualFailuresWins() throws {
        let merged = try merge([
            result(.failed(counterexample: "7")), result(.failed(counterexample: "8"), seed: Self.second),
        ])
        #expect(merged.outcome == .failed(counterexample: "c=1 — 7"))
        #expect(merged.seed == Self.first)
    }

    // MARK: - Expected violations

    @Test("an expected violation is reported, with its carrier, wherever it falls", arguments: 0 ... 2)
    func anExpectedViolationIsKept(position: Int) throws {
        var carriers = Array(repeating: [result(.passed)], count: 3)
        carriers[position] = [
            result(
                .expectedViolation(reason: "by design", counterexample: "7"), tier: .conventional, seed: Self.second
            ),
        ]
        let merged = try merge(carriers[0], carriers[1], carriers[2])
        #expect(merged.outcome == .expectedViolation(
            reason: "by design", counterexample: "c=\(position + 1) — 7"
        ))
        #expect(merged.tier == .conventional)
        #expect(merged.seed == Self.second)
        #expect(merged.trials == 30)
    }

    @Test("the walk goes on past an expected violation")
    func anExpectedViolationDoesNotStopTheWalk() async throws {
        let results = try await checkEveryCarrier(
            of: Every.elements("bound", in: [2, 1]),
            options: LawCheckOptions(suppressions: [
                .intentionalViolation(LawIdentifier(protocolName: "Spike", lawName: "isZero"), reason: "by design"),
            ])
        ) { bound, options in
            try await checkEveryCase(
                of: Every.elements("value", in: 0 ..< bound), law: "Spike.isZero", options: options
            ) { $0 == 0 }
        }
        #expect(results.first?.counterexample?.hasPrefix("bound=2 — ") == true)
        #expect(results.first?.coverage == SpaceCoverage(casesRun: 2, spaceSize: 2))
    }

    @Test("the first carrier with an expected violation is the one named")
    func theFirstExpectedViolationWins() throws {
        let merged = try merge(
            [result(.expectedViolation(reason: "by design", counterexample: "7"))],
            [result(.expectedViolation(reason: "by design", counterexample: "8"))]
        )
        #expect(merged.counterexample == "c=1 — 7")
    }

    @Test("a real failure outranks an earlier expected violation, however mild")
    func aFailureOutranksAnExpectedViolation() throws {
        let merged = try merge(
            [result(.expectedViolation(reason: "by design", counterexample: "7"))],
            [result(.failed(counterexample: "8"), tier: .heuristic)]
        )
        #expect(merged.outcome == .failed(counterexample: "c=2 — 8"))
        #expect(merged.tier == .heuristic)
    }

    // MARK: - Totals

    /// A walked `Hashable` run over 2 and then 3 numbers compares 4 and 9 pairs,
    /// of which 2 and 3 are equal. The trials were added up and the applications
    /// were not, so the result said 2 of 13.
    @Test("a conditional law's applications add up as its trials do")
    func applicationsAddUp() async throws {
        let results = try await checkEveryCarrier(of: Every.elements("size", in: [2, 3])) { size, options in
            try await checkHashablePropertyLaws(
                overEvery: Every.elements("value", in: 0 ..< size), options: options, laws: .ownOnly
            )
        }
        let consistency = try #require(results.first { $0.protocolLaw == "Hashable.equalityConsistency" })
        #expect(consistency.trials == 13)
        #expect(consistency.applications == 5)
        let unconditional = try #require(results.first { $0.protocolLaw == "Hashable.stabilityWithinProcess" })
        #expect(unconditional.applications == nil)
    }

    /// The totals cover every carrier checked, whichever of them failed.
    @Test("what was counted or collected adds up, up to and including a failure", arguments: [true, false])
    func totalsAddUp(secondFails: Bool) throws {
        func measured(_ outcome: CheckResult.Outcome, _ count: Int) -> CheckResult {
            var counted = result(outcome, trials: count)
            counted.applications = count
            counted.pairedDraws = PairedDraws(draws: count, pairs: count * 10)
            counted.nearMisses = ["near \(count)"]
            counted.coverageHints = CoverageHints(inputClasses: ["even": count], boundaryHits: ["b\(count)": 1])
            return counted
        }
        let merged = try merge(
            [measured(.passed, 2)], [measured(secondFails ? .failed(counterexample: "7") : .passed, 3)]
        )
        #expect(merged.isViolation == secondFails)
        #expect(merged.trials == 5)
        #expect(merged.applications == 5)
        #expect(merged.pairedDraws == PairedDraws(draws: 5, pairs: 50))
        // A report prints the first few, so the failing carrier's lead.
        #expect(merged.nearMisses == (secondFails
            ? ["c=2 — near 3", "c=1 — near 2"]
            : ["c=1 — near 2", "c=2 — near 3"]))
        #expect(merged.coverageHints == CoverageHints(inputClasses: ["even": 5], boundaryHits: ["b2": 1, "b3": 1]))
    }

    /// Skipped for one carrier, a law counted nothing there.
    @Test("a count one carrier didn't make leaves the other's as it was", arguments: [true, false])
    func aMissingCountAddsNothing(countedFirst: Bool) throws {
        var counted = result(.passed)
        counted.applications = 5
        let uncounted = result(.passed, trials: 0)
        let merged = try countedFirst ? merge([counted], [uncounted]) : merge([uncounted], [counted])
        #expect(merged.applications == 5)
        #expect(merged.pairedDraws == nil)
    }

    /// 100 pooled draws make 4,950 pairs; a walk compares one pair per trial.
    @Test("pooled and walked carriers count in the same unit", arguments: [true, false])
    func pooledAndWalkedCountsMix(pooledFirst: Bool) throws {
        var pooled = result(.passed, trials: 100)
        pooled.applications = 3
        pooled.pairedDraws = PairedDraws(draws: 100, pairs: 4_950)
        var walked = result(.passed, trials: 40_000)
        walked.applications = 20_000
        let merged = try pooledFirst ? merge([pooled], [walked]) : merge([walked], [pooled])
        #expect(merged.pairedDraws == PairedDraws(draws: 40_100, pairs: 44_950))
        #expect(merged.applications == 20_003)
    }

    /// `nil` means the law doesn't track the thing, which a total must not turn
    /// into "tracked, and found none".
    @Test("a law that tracks nothing still says so")
    func untrackedStaysNil() throws {
        let merged = try merge([result(.passed)], [result(.passed)])
        #expect(merged.applications == nil)
        #expect(merged.pairedDraws == nil)
        #expect(merged.nearMisses == nil)
        #expect(merged.coverageHints == nil)
    }
}
