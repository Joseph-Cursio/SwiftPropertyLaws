import PropertyBased
@testable import PropertyLawKit
import Testing

struct FixedWidthIntegerLawsTests {

    @Test func intsPassAllOwnLaws() async throws {
        let results = try await checkFixedWidthIntegerPropertyLaws(
            for: Int.self,
            using: Gen<Int>.boundedForArithmetic(),
            options: LawCheckOptions(budget: .sanity),
            laws: .ownOnly
        )
        for result in results {
            #expect(result.isViolation == false, "\(result.protocolLaw) should pass for Int")
        }
        #expect(results.count == 9)
    }

    @Test func int32sPassAllLaws() async throws {
        let results = try await checkFixedWidthIntegerPropertyLaws(
            for: Int32.self,
            using: Gen<Int32>.boundedForArithmetic(),
            options: LawCheckOptions(budget: .sanity)
        )
        for result in results {
            #expect(result.isViolation == false, "\(result.protocolLaw) should pass for Int32")
        }
    }

    @Test func uintsPassAllLaws() async throws {
        let results = try await checkFixedWidthIntegerPropertyLaws(
            for: UInt.self,
            using: Gen<UInt>.boundedForArithmetic(),
            options: LawCheckOptions(budget: .sanity)
        )
        for result in results {
            #expect(result.isViolation == false, "\(result.protocolLaw) should pass for UInt")
        }
    }

    @Test func defaultRunsBinaryIntegerInheritedFirst() async throws {
        let results = try await checkFixedWidthIntegerPropertyLaws(
            for: Int.self,
            using: Gen<Int>.boundedForArithmetic(),
            options: LawCheckOptions(budget: .sanity)
        )
        let laws = results.map(\.protocolLaw)
        let firstFixedWidthIndex = try #require(laws.firstIndex { $0.hasPrefix("FixedWidthInteger.") })
        let inheritedLaws = laws[..<firstFixedWidthIndex]
        #expect(inheritedLaws.contains { $0.hasPrefix("AdditiveArithmetic.") })
        #expect(inheritedLaws.contains { $0.hasPrefix("Numeric.") })
        #expect(inheritedLaws.contains { $0.hasPrefix("BinaryInteger.") })
        // 5 AdditiveArithmetic + 6 Numeric + 16 BinaryInteger = 27 inherited
        #expect(inheritedLaws.count == 27)
    }

    @Test func tiersAreReportedAsStrict() async throws {
        let results = try await checkFixedWidthIntegerPropertyLaws(
            for: Int.self,
            using: Gen<Int>.boundedForArithmetic(),
            options: LawCheckOptions(budget: .sanity),
            laws: .ownOnly
        )
        #expect(results.allSatisfy { $0.tier == .strict })
    }

    @Test func lawNamesMatchPRD() async throws {
        let results = try await checkFixedWidthIntegerPropertyLaws(
            for: Int.self,
            using: Gen<Int>.boundedForArithmetic(),
            options: LawCheckOptions(budget: .sanity),
            laws: .ownOnly
        )
        let names = Set(results.map(\.protocolLaw))
        #expect(names == [
            "FixedWidthInteger.bitWidthMatchesType",
            "FixedWidthInteger.addingReportingOverflowConsistency",
            "FixedWidthInteger.subtractingReportingOverflowConsistency",
            "FixedWidthInteger.multipliedReportingOverflowConsistency",
            "FixedWidthInteger.dividedReportingOverflowOnDivByZero",
            "FixedWidthInteger.wrappingArithmeticDoesNotTrap",
            "FixedWidthInteger.minMaxBoundsAreReachable",
            "FixedWidthInteger.byteSwappedInvolution",
            "FixedWidthInteger.nonzeroBitCountRange",
        ])
    }

    private func passesOwnLaws<Value: FixedWidthInteger & Sendable>(_: Value.Type) async throws -> Bool {
        let results = try await checkFixedWidthIntegerPropertyLaws(
            using: Gen<UInt64>.uint64().map { Value(truncatingIfNeeded: $0) }, laws: .ownOnly
        )
        return results.allSatisfy { $0.outcome == .passed }
    }

    /// The overflow laws work out for themselves when `max` and `min` overflow.
    /// The values here come from the type's whole range.
    @Test func everyStandardIntegerPasses() async throws {
        #expect(try await passesOwnLaws(Int8.self))
        #expect(try await passesOwnLaws(Int16.self))
        #expect(try await passesOwnLaws(Int32.self))
        #expect(try await passesOwnLaws(Int64.self))
        #expect(try await passesOwnLaws(Int.self))
        #expect(try await passesOwnLaws(UInt8.self))
        #expect(try await passesOwnLaws(UInt16.self))
        #expect(try await passesOwnLaws(UInt32.self))
        #expect(try await passesOwnLaws(UInt64.self))
        #expect(try await passesOwnLaws(UInt.self))
    }

    @Test func aTwoBitIntegerPasses() async throws {
        #expect(try await passesOwnLaws(TwoBitInteger.self))
    }

    /// Every operand of the two 8-bit types.
    @Test func theExpectedFlagsAreRight() {
        for operand in Int8.min ... Int8.max {
            #expect(OverflowFlagAtBounds<Int8>.adding.counterexample(for: operand) == nil)
            #expect(OverflowFlagAtBounds<Int8>.subtracting.counterexample(for: operand) == nil)
            #expect(OverflowFlagAtBounds<Int8>.multiplying.counterexample(for: operand) == nil)
        }
        for operand in UInt8.min ... UInt8.max {
            #expect(OverflowFlagAtBounds<UInt8>.adding.counterexample(for: operand) == nil)
            #expect(OverflowFlagAtBounds<UInt8>.subtracting.counterexample(for: operand) == nil)
            #expect(OverflowFlagAtBounds<UInt8>.multiplying.counterexample(for: operand) == nil)
        }
    }
}
