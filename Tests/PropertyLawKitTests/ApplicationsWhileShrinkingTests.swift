import PropertyBased
@testable import PropertyLawKit
import Testing

/// Shrinking a failure runs the law again on smaller values. Those runs were
/// counted as trials in which the law's condition held (issue #166).
@Suite("Shrinking doesn't change how often a law applied")
struct ApplicationsWhileShrinkingTests {

    /// Equal within one degree, which isn't transitive.
    private struct Temperature: Equatable, Sendable {
        var degrees: Int

        static func == (left: Self, right: Self) -> Bool { abs(left.degrees - right.degrees) <= 1 }
    }

    /// Two of these are always equal, though a comparator can tell them apart.
    private struct Lookalike: Equatable, Sendable {
        var number: Int

        static func == (_: Self, _: Self) -> Bool { true }
    }

    private let seed = RareAntecedentTests.mixedSeed(3)

    private func result(
        of law: String, _ check: () async throws -> [CheckResult]
    ) async throws -> CheckResult {
        var results: [CheckResult] = []
        _ = try await recordedWarnings {
            do {
                results = try await check()
            } catch let violation as PropertyLawViolation {
                results = violation.allResults
            }
        }
        let found = try #require(results.first { $0.protocolLaw == law })
        #expect(found.isViolation)
        return found
    }

    private func transitivity(
        _ pairing: EqualValuePairing, shrink: (@Sendable (Temperature) -> [Temperature])?
    ) async throws -> CheckResult {
        try await result(of: "Equatable.transitivity") {
            try await checkEquatablePropertyLaws(
                using: Gen<Int>.int(in: 18 ... 40).map { Temperature(degrees: $0) },
                options: LawCheckOptions(seed: seed, equalValuePairing: pairing),
                shrink: shrink
            )
        }
    }

    /// A smaller first value can equal the second, and then the law applies and holds.
    @Test(arguments: [EqualValuePairing.independent, .everyPairOfDraws])
    func theCountIsTheSameWithAShrinker(pairing: EqualValuePairing) async throws {
        let plain = try await transitivity(pairing, shrink: nil)
        let shrunk = try await transitivity(pairing) { value in
            value.degrees > 0 ? [Temperature(degrees: value.degrees - 1)] : []
        }
        #expect(try #require(plain.applications) > 0)
        #expect(shrunk.applications == plain.applications)
        #expect(shrunk.trials == plain.trials)
    }

    /// The first two distinct values fail, so the law applied once.
    @Test func discriminationAppliesOnceWhenItsFirstCaseFails() async throws {
        let law = try await result(of: "StrictWeakOrdering.discrimination") {
            try await checkComparatorDiscriminates(
                sampling: Every.elements("n", in: 0 ..< 100),
                by: { _, _ in false },
                distinct: !=,
                options: LawCheckOptions(seed: seed)
            )
        }
        #expect(law.shrinkSteps > 0)
        #expect(law.applications == 1)
    }

    /// Rock, paper, scissors: a chain never comes out right.
    @Test func orderTransitivityAppliesOnceWhenItsFirstChainFails() async throws {
        let law = try await result(of: "StrictWeakOrdering.transitivity") {
            try await checkStrictWeakOrderingLaws(
                sampling: Every.elements("n", in: 0 ..< 99),
                by: { ($1 - $0 + 99) % 3 == 1 },
                options: LawCheckOptions(seed: seed)
            )
        }
        #expect(law.shrinkSteps > 0)
        #expect(law.applications == 1)
    }

    /// Any two values are equal, so the law applies in every trial.
    @Test func congruenceAppliesInEachTrialAndNoMore() async throws {
        let law = try await result(of: "StrictWeakOrdering.congruence") {
            try await checkComparatorIsCongruent(
                sampling: Every.elements("n", in: (0 ..< 100).map { Lookalike(number: $0) }),
                by: { $0.number / 40 < $1.number / 40 },
                options: LawCheckOptions(seed: seed)
            )
        }
        #expect(law.shrinkSteps > 0)
        #expect(law.applications == law.trials)
    }
}
