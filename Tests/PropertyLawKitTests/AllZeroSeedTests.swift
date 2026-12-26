import PropertyBased
@testable import PropertyLawKit
import Testing

/// `Xoshiro` never leaves an all-zero state, so a check given such a seed drew
/// one value for ever, or never finished (issue #170).
///
/// Every range here has a power of two of values. For any other size the
/// standard library retries a draw of 0, so without the fix these tests would
/// hang instead of failing.
@Suite("A seed of zeros")
struct AllZeroSeedTests {
    private static let zeros = Seed(stateA: 0, stateB: 0, stateC: 0, stateD: 0)
    private static let options = LawCheckOptions(budget: .sanity, seed: zeros)

    @Test("draws different values in a per-trial law")
    func aPerTrialLawVariesItsInputs() async {
        let recorder = DrawRecorder()
        let result = await runUnaryLaw(
            "Spike.unary", generator: Gen<Int>.int(in: 0 ... 1_023), options: Self.options,
            property: { recorder.record($0) }, formatCounterexample: { sample, _ in "\(sample)" }
        )
        #expect(Set(recorder.values).count > 50)
        #expect(result.seed != Self.zeros, "the result gives the seed that was used")
    }

    @Test("draws different values in a pooled law and in an aggregate one")
    func theOtherDriversVaryTheirInputs() async throws {
        var pooled = Self.options
        pooled.equalValuePairing = .everyPairOfDraws
        let warnings = try await recordedWarnings {
            let results = try await checkHashablePropertyLaws(
                using: Gen<Int>.int(in: 0 ... 1_023), options: pooled,
                coverage: AnyCoverageClassifier(classify: { (["\($0)"], []) })
            )
            // `Hashable.distribution` is the aggregate law. Its classes are the values it drew.
            let distribution = try #require(results.first { $0.protocolLaw == "Hashable.distribution" })
            #expect(try #require(distribution.coverageHints).inputClasses.count > 50)
            #expect(Set(results.map(\.seed)).count == 1)
            let consistency = try #require(results.first { $0.protocolLaw == "Hashable.equalityConsistency" })
            // If every draw were the same, each of the 4,950 pairs would be equal.
            #expect(try #require(consistency.applications) < 100)
        }
        #expect(warnings.isEmpty, "\(warnings)")
    }

    @Test("fails the same way when it is replayed, from either seed")
    func aFailureReplays() async throws {
        func failure(from seed: Seed) async -> CheckResult {
            await runUnaryLaw(
                "Spike.unary", generator: Gen<Int>.int(in: 0 ... 1_023),
                options: LawCheckOptions(seed: seed),
                property: { $0 < 900 }, formatCounterexample: { sample, _ in "\(sample)" }
            )
        }
        let first = await failure(from: Self.zeros)
        #expect(first.isViolation)
        #expect(await failure(from: Self.zeros) == first)
        let printed = try #require(Seed(base64: first.seed.description))
        #expect(await failure(from: printed) == first)
    }

    @Test("keeps its own text, so it still reads back as itself")
    func itsTextRoundTrips() {
        #expect(Seed(base64: Self.zeros.description) == Self.zeros)
    }

    @Test("is the only seed that is replaced", arguments: [
        Seed(stateA: 1, stateB: 0, stateC: 0, stateD: 0), Seed(stateA: 0, stateB: 1, stateC: 0, stateD: 0),
        Seed(stateA: 0, stateB: 0, stateC: 1, stateD: 0), Seed(stateA: 0, stateB: 0, stateC: 0, stateD: 1),
    ])
    func otherSeedsAreUsedAsGiven(seed: Seed) {
        #expect(Seed(xoshiro: seed.makeXoshiro()) == seed)
    }
}
