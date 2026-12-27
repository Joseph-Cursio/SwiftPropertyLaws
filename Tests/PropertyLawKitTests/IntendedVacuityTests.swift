@testable import PropertyLawKit
import Testing

/// A comparator law that never met its condition fails after it has run. An
/// intended violation has to cover that failure too (issue #174).
@Suite("A comparator law that never applied can be marked as intended")
struct IntendedVacuityTests {

    /// The laws that report when they never applied.
    enum ConditionalLaw: String, CaseIterable {
        case transitivity, discrimination, congruence
    }

    /// Isn't equal to any value, itself included, so congruence never applies.
    private struct Lonely: Equatable, Sendable {
        static func == (_: Self, _: Self) -> Bool { false }
    }

    private func check(
        _ law: ConditionalLaw,
        walking: Bool = true,
        marking marked: ConditionalLaw,
        enforcement: EnforcementMode
    ) async throws -> CheckResult {
        let options = LawCheckOptions(
            budget: .sanity,
            enforcement: enforcement,
            suppressions: [
                .intentionalViolation(
                    LawIdentifier(protocolName: "StrictWeakOrdering", lawName: marked.rawValue),
                    reason: "only one price so far"
                ),
            ]
        )
        let price = Every.elements("price", in: [42])
        let lonely = Every.elements("lonely", in: [Lonely()])
        let results = switch law {
        case .transitivity:
            walking
                ? try await checkStrictWeakOrderingLaws(overEvery: price, by: <, options: options)
                : try await checkStrictWeakOrderingLaws(sampling: price, by: <, options: options)

        case .discrimination:
            walking
                ? try await checkComparatorDiscriminates(overEvery: price, by: <, distinct: !=, options: options)
                : try await checkComparatorDiscriminates(sampling: price, by: <, distinct: !=, options: options)

        case .congruence:
            walking
                ? try await checkComparatorIsCongruent(overEvery: lonely, by: { _, _ in false }, options: options)
                : try await checkComparatorIsCongruent(sampling: lonely, by: { _, _ in false }, options: options)
        }
        return try #require(results.first { $0.protocolLaw == "StrictWeakOrdering.\(law)" })
    }

    @Test(arguments: ConditionalLaw.allCases, [true, false])
    func nothingIsThrownUnderStrictEnforcement(law: ConditionalLaw, walking: Bool) async throws {
        let result = try await check(law, walking: walking, marking: law, enforcement: .strict)
        guard case let .expectedViolation(reason, counterexample) = result.outcome else {
            Issue.record("\(result.outcome)")
            return
        }
        #expect(reason == "only one price so far")
        #expect(counterexample.hasPrefix("vacuous: "), "\(counterexample)")
        #expect(result.applications == 0)
    }

    @Test(arguments: ConditionalLaw.allCases)
    func nothingIsWarnedAboutByDefault(law: ConditionalLaw) async throws {
        let warnings = try await recordedWarnings {
            _ = try await check(law, marking: law, enforcement: .default)
        }
        #expect(warnings.isEmpty)
    }

    @Test(arguments: [(ConditionalLaw.transitivity, ConditionalLaw.congruence), (.discrimination, .transitivity)])
    func aMarkOnAnotherLawExcusesNothing(law: ConditionalLaw, marked: ConditionalLaw) async throws {
        await #expect(throws: PropertyLawViolation.self) {
            try await check(law, marking: marked, enforcement: .strict)
        }
    }

    /// One price can't show a tie, two different ones have none, and the last two tie.
    @Test(arguments: [true, false])
    func aRealCounterexampleOnALaterCarrierIsReported(marked: Bool) async throws {
        let mark = LawSuppression.intentionalViolation(.strictWeakOrdering(.discrimination), reason: "ties are fine")
        let options = LawCheckOptions(suppressions: marked ? [mark] : [])
        var results: [CheckResult] = []
        let warnings = try await recordedWarnings {
            results = try await checkEveryCarrier(
                of: Every.elements("prices", in: [[42], [10, 20], [10, 11]]), options: options
            ) { prices, options in
                try await checkComparatorDiscriminates(
                    overEvery: Every.elements("price", in: prices),
                    by: { $0 / 10 < $1 / 10 },
                    distinct: !=,
                    options: options
                )
            }
        }
        let result = try #require(results.first)
        #expect(result.isViolation == !marked)
        #expect(warnings.isEmpty == marked)
        #expect(result.counterexample?.hasPrefix("prices=[10, 11] — ") == true, "\(result)")
    }

    @Test func aCarrierWhereTheLawNeverAppliedIsReportedWhenNoneRefutesIt() async throws {
        let options = LawCheckOptions(suppressions: [
            .intentionalViolation(.strictWeakOrdering(.discrimination), reason: "one price"),
        ])
        let results = try await checkEveryCarrier(
            of: Every.elements("prices", in: [[42], [43], [10, 20]]), options: options
        ) { prices, options in
            try await checkComparatorDiscriminates(
                overEvery: Every.elements("price", in: prices), by: <, distinct: !=, options: options
            )
        }
        #expect(results.first?.counterexample?.hasPrefix("prices=[42] — vacuous: ") == true, "\(results)")
    }

    /// A caller can't see the mark that a walk uses, so it mustn't tell two results apart.
    @Test func theResultEqualsOneMadeOfItsPublicParts() async throws {
        for carriers in [1, 2] {
            let results = try await checkEveryCarrier(
                of: Every.elements("price", in: 1 ... carriers),
                options: LawCheckOptions(suppressions: [
                    .intentionalViolation(.strictWeakOrdering(.discrimination), reason: "one price"),
                ])
            ) { price, options in
                try await checkComparatorDiscriminates(
                    overEvery: Every.elements("price", in: [price]), by: <, distinct: !=, options: options
                )
            }
            #expect(results.map(\.neverApplied) == [false])
        }
        let result = try await check(.discrimination, marking: .discrimination, enforcement: .strict)
        let copy = CheckResult(
            protocolLaw: result.protocolLaw,
            tier: result.tier,
            trials: result.trials,
            seed: result.seed,
            environment: result.environment,
            outcome: result.outcome,
            coverage: result.coverage,
            applications: result.applications
        )
        #expect(copy == result)
    }

    /// The mark covers a law that ran. A budget of no trials is still refused.
    @Test func aRefusedBudgetIsStillReported() async throws {
        await #expect(throws: PropertyLawViolation.self) {
            try await checkComparatorDiscriminates(
                sampling: Every.elements("price", in: [42]),
                by: <,
                distinct: !=,
                options: LawCheckOptions(
                    budget: .custom(trials: 0),
                    enforcement: .strict,
                    suppressions: [.intentionalViolation(.strictWeakOrdering(.discrimination), reason: "one price")]
                )
            )
        }
    }
}
