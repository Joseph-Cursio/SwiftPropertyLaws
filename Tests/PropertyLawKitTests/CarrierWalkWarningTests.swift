@testable import PropertyLawKit
import Testing

/// `checkEveryCarrier` goes on past a failure that only warns, and stops at one
/// that throws (issue #176).
@Suite("A carrier walk and failures that only warn")
struct CarrierWalkWarningTests {

    private actor Visits {
        var seen: [Int] = []

        func add(_ carrier: Int) { seen.append(carrier) }
    }

    /// Runs one walked law whose tier is chosen per carrier, over carriers 1, 2
    /// and 3, and hands back the results however they arrived.
    private func walk(
        failing tiers: [Int: StrictnessTier],
        enforcement: EnforcementMode = .default
    ) async throws -> (results: [CheckResult], threw: Bool) {
        var outcome: (results: [CheckResult], threw: Bool) = ([], false)
        _ = try await recordedWarnings {
            do {
                outcome.results = try await checkEveryCarrier(
                    of: Every.elements("carrier", in: 1 ... 3),
                    options: LawCheckOptions(enforcement: enforcement)
                ) { carrier, options in
                    try await checkEveryCase(
                        of: Every.elements("value", in: [0]),
                        law: "Spike.law",
                        tier: tiers[carrier] ?? .strict,
                        options: options
                    ) { _ in tiers[carrier] == nil }
                }
            } catch let violation as PropertyLawViolation {
                outcome = (violation.results, true)
            }
        }
        return outcome
    }

    /// The walk stopped at the warning, so the carrier with the real failure was
    /// never checked and the test passed (issue #176).
    @Test("a warning doesn't hide a later carrier's Strict failure")
    func aWarningDoesNotHideALaterFailure() async throws {
        let (results, threw) = try await walk(failing: [1: .conventional, 2: .strict])
        #expect(threw)
        let result = try #require(results.first)
        #expect(result.tier == .strict)
        #expect(result.counterexample?.hasPrefix("carrier=2 — ") == true)
        #expect(result.coverage == SpaceCoverage(casesRun: 2, spaceSize: 3), "a Strict failure still stops the walk")
        #expect(ViolationFormatter.format(result).contains("[Strict, failed at case 2 of 3]"))
    }

    /// The report names the first carrier that warned, not the last one walked.
    @Test("a walk that only warns covers every carrier and reports the first", arguments: [
        StrictnessTier.conventional, .heuristic,
    ])
    func aWalkThatOnlyWarnsGoesOn(tier: StrictnessTier) async throws {
        let (results, threw) = try await walk(failing: [2: tier, 3: tier])
        #expect(!threw)
        let result = try #require(results.first)
        #expect(result.counterexample?.hasPrefix("carrier=2 — ") == true)
        #expect(result.trials == 3)
        #expect(result.coverage == SpaceCoverage(casesRun: 3, spaceSize: 3))
        #expect(ViolationFormatter.format(result).contains("failed at case 2 of 3, walked all 3 cases]"))
    }

    /// With strict enforcement every failure throws, so there is nothing to go on for.
    @Test("with strict enforcement the walk stops at any failure")
    func strictEnforcementStopsAtAnyFailure() async throws {
        let (results, threw) = try await walk(failing: [1: .heuristic, 2: .strict], enforcement: .strict)
        #expect(threw)
        let result = try #require(results.first)
        #expect(result.tier == .heuristic)
        #expect(result.coverage == SpaceCoverage(casesRun: 1, spaceSize: 3))
    }

    /// The laws after a failing one are absorbed too, and a pass among them must
    /// not send the walk on.
    @Test("a law that passes after the one that throws doesn't restart the walk")
    func aLaterPassDoesNotRestartTheWalk() async throws {
        let visits = Visits()
        await #expect(throws: PropertyLawViolation.self) {
            _ = try await checkEveryCarrier(
                of: Every.elements("carrier", in: 1 ... 3), options: LawCheckOptions(enforcement: .strict)
            ) { carrier, options in
                await visits.add(carrier)
                let space = Every.elements("value", in: [0])
                // The suite's own enforcement, or the failing check would throw and end the suite.
                var lenient = options
                lenient.enforcement = .default
                var results: [CheckResult] = []
                _ = try await recordedWarnings { [lenient] in
                    results = try await checkEveryCase(
                        of: space, law: "Spike.fails", tier: .heuristic, options: lenient
                    ) { _ in false }
                }
                return try await results + checkEveryCase(of: space, law: "Spike.holds", options: options) { _ in true }
            }
        }
        #expect(await visits.seen == [1])
    }

    /// A shortened space knows its full size, and so does a warning passed on the way.
    @Test("a warning on a shortened walk doesn't claim the whole space")
    func aWarningOnAShortenedWalk() async throws {
        var results: [CheckResult] = []
        _ = try await recordedWarnings {
            let carriers = Every.elements("carrier", in: 1 ... 5).prefix(3)
            results = try await checkEveryCarrier(of: carriers) { carrier, options in
                try await checkEveryCase(
                    of: Every.elements("value", in: [0]), law: "Spike.law", tier: .heuristic, options: options
                ) { _ in carrier != 2 }
            }
        }
        let report = ViolationFormatter.format(try #require(results.first))
        #expect(report.contains("failed at case 2 of 5, walked 3 of 5 cases]"), "\(report)")
    }

    /// The inner walk fails at its third carrier, the outer one at its second.
    @Test("a walk inside a walk reports the outer position")
    func aNestedWalkReportsTheOuterPosition() async throws {
        var results: [CheckResult] = []
        _ = try await recordedWarnings {
            results = try await checkEveryCarrier(of: Every.elements("outer", in: 1 ... 3)) { outer, options in
                let carriers = Every.elements("inner", in: 1 ... 4)
                return try await checkEveryCarrier(of: carriers, options: options) { inner, options in
                    try await checkEveryCase(
                        of: Every.elements("value", in: [0]), law: "Spike.law", tier: .heuristic, options: options
                    ) { _ in outer != 2 || inner != 3 }
                }
            }
        }
        let result = try #require(results.first)
        #expect(result.counterexample?.hasPrefix("outer=2 — inner=3 — ") == true)
        let report = ViolationFormatter.format(result)
        #expect(report.contains("failed at case 2 of 3, walked all 3 cases]"), "\(report)")
    }
}
