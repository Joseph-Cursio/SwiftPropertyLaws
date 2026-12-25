@testable import PropertyLawKit
import Testing

/// A failure found inside a `checkEveryCarrier` suite is reported once, as the
/// caller's enforcement says (issue #164).
@Suite("One report per failure in a carrier walk")
struct CarrierFailureReportTests {

    private struct SetupError: Error {}

    private struct Run {
        let results: [CheckResult]
        let error: (any Error)?
        let warnings: [String]
    }

    private static func law(
        _ name: String, _ tier: StrictnessTier, holds: Bool, _ options: LawCheckOptions
    ) async throws -> [CheckResult] {
        try await checkEveryCase(
            of: Every.elements("value", in: [0]), law: name, tier: tier, options: options
        ) { _ in holds }
    }

    /// Runs `suite` over carriers 1, 2 and 3.
    private func walk(
        _ enforcement: EnforcementMode = .default,
        suite: @Sendable (Int, LawCheckOptions) async throws -> [CheckResult]
    ) async -> Run {
        var results: [CheckResult] = []
        var thrown: (any Error)?
        let warnings = await recordedWarnings {
            do {
                results = try await checkEveryCarrier(
                    of: Every.elements("carrier", in: 1 ... 3),
                    options: LawCheckOptions(enforcement: enforcement),
                    suite: suite
                )
            } catch {
                thrown = error
            }
        }
        return Run(results: results, error: thrown, warnings: warnings)
    }

    @Test("a law that warns is warned about once for each carrier that breaks it, by name")
    func aWalkWarnsOncePerCarrier() async throws {
        let run = await walk { try await Self.law("Spike.law", .heuristic, holds: $0 == 1, $1) }
        #expect(run.error == nil)
        #expect(lawsReported(in: run.warnings) == ["Spike.law", "Spike.law"])
        #expect(run.warnings.first?.contains("Counterexample: carrier=2 — value=0") == true, "\(run.warnings)")
        #expect(run.warnings.last?.contains("Counterexample: carrier=3 — value=0") == true, "\(run.warnings)")
        #expect(run.results.first?.counterexample == "carrier=2 — value=0", "the name is added once")
    }

    @Test("a strict walk throws a Conventional failure and warns about nothing")
    func aStrictWalkOnlyThrows() async throws {
        let run = await walk(.strict) { try await Self.law("Spike.law", .conventional, holds: false, $1) }
        let violation = try #require(run.error as? PropertyLawViolation)
        #expect(violation.results.map(\.counterexample) == ["carrier=1 — value=0"])
        #expect(run.warnings.isEmpty)
    }

    /// Its `==` never holds and its `<` is written as `<=`, so the inherited
    /// check and the check itself both have a failure.
    private struct Unequal: Comparable {
        let number: Int

        static func == (_: Self, _: Self) -> Bool { false }
        static func < (left: Self, right: Self) -> Bool { left.number <= right.number }
    }

    /// The Strict failures used to be thrown without the Conventional one.
    @Test("a strict walk names every failure of a check and of the laws it inherits")
    func aStrictWalkNamesEveryFailure() async throws {
        let run = await walk(.strict) { _, options in
            try await checkComparablePropertyLaws(
                overEvery: Every.elements("number", in: 1 ... 3).map(Unequal.init), options: options
            )
        }
        let violation = try #require(run.error as? PropertyLawViolation)
        let laws = violation.results.map(\.protocolLaw)
        #expect(laws.contains("Equatable.reflexivity"))
        #expect(laws.contains("Comparable.irreflexivity"))
        #expect(laws.contains("Comparable.totality"), "Conventional: \(laws)")
        #expect(violation.results.allSatisfy { $0.counterexample?.hasPrefix("carrier=1 — ") == true })
        #expect(run.warnings.isEmpty)
    }

    /// The suite is the caller's own code, and may drop its checks' results.
    @Test("failures the suite doesn't return are still warned about")
    func droppedFailuresAreStillWarnedAbout() async throws {
        let run = await walk { carrier, options in
            _ = try await Self.law("Spike.first", .conventional, holds: carrier != 2, options)
            _ = try await Self.law("Spike.second", .heuristic, holds: carrier != 2, options)
            return try await Self.law("Spike.returned", .strict, holds: true, options)
        }
        #expect(run.error == nil)
        #expect(lawsReported(in: run.warnings) == ["Spike.first", "Spike.second"])
        #expect(run.warnings.allSatisfy { $0.contains("carrier=2 — ") })
    }

    /// The Conventional failure was only warned about, and the walk passed.
    @Test("a failure that throws ends the suite, whatever the suite would have returned", arguments: [
        (EnforcementMode.default, StrictnessTier.strict), (.strict, .conventional),
    ])
    func aDroppedFailureThatThrows(enforcement: EnforcementMode, tier: StrictnessTier) async throws {
        let pastTheCheck = Kept()
        let run = await walk(enforcement) { _, options in
            _ = try await Self.law("Spike.dropped", tier, holds: false, options)
            await pastTheCheck.keep(options)
            return []
        }
        let violation = try #require(run.error as? PropertyLawViolation)
        #expect(violation.results.map(\.protocolLaw) == ["Spike.dropped"])
        #expect(run.warnings.isEmpty)
        #expect(await pastTheCheck.options == nil)
    }

    /// A caller can accept a failure where the check runs, so the warning can't
    /// wait for the end of the walk.
    @Test("withKnownIssue in the suite absorbs its check's failure", arguments: [EnforcementMode.default, .strict])
    func aKnownIssueInTheSuiteIsAbsorbed(enforcement: EnforcementMode) async throws {
        let run = await walk(enforcement) { _, options in
            await withKnownIssue("expected here") {
                _ = try await Self.law("Spike.law", .conventional, holds: false, options)
            }
            return []
        }
        #expect(run.error == nil)
        #expect(run.warnings.isEmpty)
    }

    @Test("an error that ends the walk doesn't lose the warnings before it")
    func warningsSurviveASuiteError() async throws {
        let run = await walk { carrier, options in
            let results = try await Self.law("Spike.law", .heuristic, holds: false, options)
            if carrier == 2 { throw SetupError() }
            return results
        }
        #expect(run.error is CarrierSuiteError)
        #expect(run.warnings.map { $0.contains("carrier=1 — ") } == [true, false])
        #expect(run.warnings.map { $0.contains("carrier=2 — ") } == [false, true])
    }

    @Test("a walk inside a walk warns once for each failure, naming both carriers")
    func aNestedWalkWarnsOnce() async throws {
        let run = await walk { _, options in
            try await checkEveryCarrier(of: Every.elements("inner", in: 1 ... 2), options: options) {
                try await Self.law("Spike.law", .heuristic, holds: $0 == 1, $1)
            }
        }
        #expect(run.error == nil)
        #expect(run.warnings.count == 3)
        for (outer, warning) in zip(1 ... 3, run.warnings) {
            #expect(warning.contains("Counterexample: carrier=\(outer) — inner=2 — value=0"), "\(warning)")
        }
        #expect(run.results.first?.trials == 6)
    }

    /// A check given options of the suite's own reports as they say.
    @Test("a warning isn't repeated when the suite uses its own options")
    func aSuiteWithItsOwnOptionsWarnsOnce() async throws {
        let run = await walk { carrier, _ in
            try await Self.law("Spike.law", .heuristic, holds: carrier != 2, LawCheckOptions())
        }
        #expect(run.error == nil)
        #expect(run.warnings.count == 1)
        #expect(run.warnings.first?.contains("carrier=2 — value=0") == true, "\(run.warnings)")
    }

    #if compiler(>=6.3)
    /// Its own warning reaches no test, so only the walk can report it here.
    /// Before Swift 6.3 that warning is an error, and would fail the whole run.
    @Test("a failure found in a detached task is still reported to the test")
    func aDetachedCheckIsReported() async throws {
        let run = await walk { carrier, options in
            try await Task.detached {
                try await Self.law("Spike.law", .heuristic, holds: carrier != 2, options)
            }.value
        }
        #expect(run.error == nil)
        #expect(run.warnings.count == 1)
        #expect(run.warnings.first?.contains("carrier=2 — value=0") == true, "\(run.warnings)")
    }
    #endif

    /// The merge keeps one failure for each law, and would drop carrier 2's.
    @Test("a failure nobody reported isn't lost behind another carrier's", arguments: [
        StrictnessTier.conventional, .heuristic,
    ])
    func anUnreportedFailureIsNotLost(tier: StrictnessTier) async throws {
        let run = await walk { carrier, options in
            guard carrier == 2 else { return try await Self.law("Spike.law", .conventional, holds: false, options) }
            return [Self.handMade("Spike.law", tier)]
        }
        #expect(run.error == nil)
        #expect(run.warnings.count == 3)
        for (carrier, warning) in zip(1 ... 3, run.warnings) {
            #expect(warning.contains("Counterexample: carrier=\(carrier) — "), "\(warning)")
        }
    }

    /// Who reported a failure is no part of what was found.
    @Test("a returned failure equals the one a strict check throws")
    func reportingDoesNotChangeTheResult() async throws {
        var returned: [CheckResult] = []
        _ = try await recordedWarnings {
            returned = try await Self.law("Spike.law", .heuristic, holds: false, LawCheckOptions())
        }
        let walked = await walk { try await Self.law("Spike.law", .heuristic, holds: $0 != 2, $1) }
        do {
            _ = try await Self.law("Spike.law", .heuristic, holds: false, LawCheckOptions(enforcement: .strict))
            Issue.record("a strict check should throw")
        } catch let violation as PropertyLawViolation {
            #expect(violation.results.map(\.isWarnedAbout) == [false])
            #expect(violation.results.map(\.outcome) == returned.map(\.outcome))
        }
        #expect(returned.map(\.isWarnedAbout) == [false])
        #expect(walked.results.map(\.isWarnedAbout) == [false])
        // Warned about under the suite's own options, then thrown by the walk.
        let strict = await walk(.strict) { _, _ in
            try await Self.law("Spike.law", .conventional, holds: false, LawCheckOptions())
        }
        let violation = try #require(strict.error as? PropertyLawViolation)
        #expect(violation.results.map(\.isWarnedAbout) == [false])
    }

    private static func handMade(_ law: String, _ tier: StrictnessTier) -> CheckResult {
        CheckResult(
            protocolLaw: law,
            tier: tier,
            trials: 1,
            seed: Seed(stateA: 0, stateB: 0, stateC: 0, stateD: 0),
            environment: .current,
            outcome: .failed(counterexample: "made by hand")
        )
    }

    /// No check ran, so nobody else has reported it.
    @Test("a failure the suite made itself is warned about by the walk")
    func aHandMadeFailureIsReported() async throws {
        let run = await walk { carrier, _ in
            carrier == 2 ? [Self.handMade("Spike.handMade", .conventional)] : []
        }
        #expect(run.error == nil)
        #expect(lawsReported(in: run.warnings) == ["Spike.handMade"])
        #expect(run.warnings.first?.contains("carrier=2 — made by hand") == true, "\(run.warnings)")
    }

    private actor Kept {
        var options: LawCheckOptions?

        func keep(_ options: LawCheckOptions) { self.options = options }
    }
}
