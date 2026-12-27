import PropertyBased
@testable import PropertyLawKit
import Testing

/// PRD §8 framework self-test gate — v1.4 floating-point cluster (M4 + M5).
///
/// `BrokenFloat` is a single `Double`-wrapping `BinaryFloatingPoint` conformer
/// carrying one scoped plant per law, so these two tests drive every
/// FloatingPoint and BinaryFloatingPoint counterexample-formatting path.
struct PlantedBugFloatingPointDetectionTests {

    // MARK: - FloatingPoint (9 always-on + 5 NaN-domain)

    @Test func brokenFloatViolatesAllFloatingPointArms() async throws {
        let violation = await #expect(throws: PropertyLawViolation.self) {
            // allowNaN: true so the five NaN-domain laws run too.
            try await checkFloatingPointPropertyLaws(
                for: BrokenFloat.self,
                using: Gen<BrokenFloat>.brokenFloat(),
                options: LawCheckOptions(budget: .sanity, allowNaN: true)
            )
        }
        let laws = Set(violation?.results.filter(\.isViolation).map(\.protocolLaw) ?? [])
        let expected: Set = [
            "FloatingPoint.infinityIsInfinite",
            "FloatingPoint.negativeInfinityComparison",
            "FloatingPoint.zeroIsZero",
            "FloatingPoint.signedZeroEquality",
            "FloatingPoint.roundedZeroIdentity",
            "FloatingPoint.additiveInverseFinite",
            "FloatingPoint.nextUpDownRoundTrip",
            "FloatingPoint.signMatchesIsLessThanZero",
            "FloatingPoint.absoluteValueNonNegative",
            "FloatingPoint.nanIsNaN",
            "FloatingPoint.nanInequality",
            "FloatingPoint.nanPropagatesAddition",
            "FloatingPoint.nanPropagatesMultiplication",
            "FloatingPoint.nanComparisonIsUnordered",
        ]
        #expect(
            expected.isSubset(of: laws),
            "missing arms: \(expected.subtracting(laws).sorted())"
        )
        // The law skips non-finite values, so its counterexample is always a
        // finite one. Inverting the formatter's guard labelled it "skipped".
        let inverse = violation?.results.first { $0.protocolLaw == "FloatingPoint.additiveInverseFinite" }
        #expect(inverse?.counterexample?.contains("skipped") == false, "\(inverse?.counterexample ?? "nil")")
    }

    // MARK: - BinaryFloatingPoint (4 own laws)

    @Test func brokenFloatViolatesAllBinaryFloatingPointArms() async throws {
        let violation = await #expect(throws: PropertyLawViolation.self) {
            try await checkBinaryFloatingPointPropertyLaws(
                for: BrokenFloat.self,
                using: Gen<BrokenFloat>.brokenFloat(),
                options: LawCheckOptions(budget: .sanity),
                laws: .ownOnly
            )
        }
        let laws = Set(violation?.results.filter(\.isViolation).map(\.protocolLaw) ?? [])
        let expected: Set = [
            "BinaryFloatingPoint.radix2Constraint",
            "BinaryFloatingPoint.significandExponentReconstruction",
            "BinaryFloatingPoint.binadeMembership",
            "BinaryFloatingPoint.convertingFromIntegerExactness",
        ]
        #expect(
            expected.isSubset(of: laws),
            "missing arms: \(expected.subtracting(laws).sorted())"
        )
    }

    #if compiler(>=6.2) && os(macOS)
    /// `BrokenFloat` makes a 0 of -1 and says that it isn't zero. `Int(exactly:)` traps on that,
    /// so about one run in 2,049 of the test above ended the whole test run. This one has a
    /// process of its own, and a seed whose first draw is -1.
    @Test func aZeroThatSaysItIsNotZeroIsReported() async {
        await #expect(processExitsWith: .success) {
            let result = try await exactnessResult(using: Gen<BrokenFloat>.brokenFloat(), firstDrawing: -1)
            precondition(result.counterexample == "n = -1; Value(exactly:) = BrokenFloat(0.0); "
                + "its isZero is false and its exponent is \(Int.min). "
                + "Only a fraction has both, so Int(exactly:) was not called")
        }
    }
    #endif

    @Test(arguments: [-2, 0, 1])
    func anotherWrongIntegerIsStillConverted(source: Int) async throws {
        let result = try await exactnessResult(using: Gen<BrokenFloat>.brokenFloat(), firstDrawing: source)
        #expect(result.counterexample == "n = \(source); Value(exactly:) = BrokenFloat(\(Double(source + 1))); "
            + "Int(exactly:) = Optional(\(source + 1))")
    }

    @Test(arguments: [-1, 0, 1])
    func theIntegersNextToZeroPassForDouble(source: Int) async throws {
        let result = try await exactnessResult(using: Gen<Double>.double(in: 0 ... 1), firstDrawing: source)
        #expect(!result.isViolation, "\(result.counterexample ?? "nil")")
    }
}

/// The result of `convertingFromIntegerExactness`, from a seed whose first draw is `source`.
/// `BrokenFloat` fails that law on every integer, so its first draw is the one reported.
private func exactnessResult<Value: BinaryFloatingPoint & Sendable>(
    using generator: Generator<Value, some SendableSequenceType>,
    firstDrawing source: Int
) async throws -> CheckResult {
    // The first draw depends on the second word only. The factor spreads the draws over the range.
    let seeds = (1 ... 100_000 as ClosedRange<UInt64>).lazy.map { word in
        Seed(stateA: 1, stateB: word &* 0x9E37_79B9_7F4A_7C15, stateC: 3, stateD: 4)
    }
    let seed = try #require(seeds.first { candidate in
        var random = candidate.makeXoshiro()
        return Int.random(in: -1_024 ... 1_024, using: &random) == source
    })
    let results: [CheckResult]
    do {
        results = try await checkBinaryFloatingPointPropertyLaws(
            using: generator, options: LawCheckOptions(budget: .sanity, seed: seed), laws: .ownOnly
        )
    } catch let violation as PropertyLawViolation {
        results = violation.results
    }
    return try #require(results.first { $0.protocolLaw == "BinaryFloatingPoint.convertingFromIntegerExactness" })
}
