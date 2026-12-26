#if os(macOS)
import Darwin
#endif
import PropertyBased // swiftlint:disable:this unused_import - used by the @PropertyLawSuite expansion
import PropertyLawKit
import PropertyLawMacro
import Testing

/// The documentation examples of `Semigroup`, `Monoid`, `CommutativeMonoid` and `Group`, checked
/// with the generators the macro derives (issue #140). Each used to draw from every `Int`, so `+`
/// overflowed and ended the test run. The names differ, because two of them are called `Counter`.
@PropertyLawSuite
// swiftlint:disable:next unused_declaration - referenced only by the @PropertyLawSuite expansion
struct EndToEndSemigroup: Semigroup, Equatable {
    var count: Int

    static func combine(_ lhs: Self, _ rhs: Self) -> Self {
        Self(count: lhs.count + rhs.count)
    }
}

@PropertyLawSuite
struct EndToEndMonoid: Monoid, Equatable {
    var count: Int

    static let identity = Self(count: 0)

    static func combine(_ lhs: Self, _ rhs: Self) -> Self {
        Self(count: lhs.count + rhs.count)
    }
}

@PropertyLawSuite
// swiftlint:disable:next unused_declaration - referenced only by the @PropertyLawSuite expansion
struct EndToEndCommutativeMonoid: CommutativeMonoid, Equatable {
    var count: Int

    static let identity = Self(count: 0)

    static func combine(_ lhs: Self, _ rhs: Self) -> Self {
        Self(count: lhs.count + rhs.count)
    }
}

@PropertyLawSuite
// swiftlint:disable:next unused_declaration - referenced only by the @PropertyLawSuite expansion
struct EndToEndGroup: Group, Equatable {
    let value: Int

    static let identity = Self(value: 0)

    static func combine(_ lhs: Self, _ rhs: Self) -> Self {
        Self(value: lhs.value + rhs.value)
    }
    static func inverse(_ value: Self) -> Self {
        Self(value: -value.value)
    }
}

/// Every width, signed and unsigned. `UInt8` has the least room.
@PropertyLawSuite
// swiftlint:disable:next unused_declaration - referenced only by the @PropertyLawSuite expansion
struct EndToEndTotals: AdditiveArithmetic, Sendable {
    let tiny: Int8
    let small: UInt8
    let medium: Int16
    let port: UInt16
    let wide: Int32
    let address: UInt32
    let long: Int64
    let bytes: UInt64

    static let zero = Self(tiny: 0, small: 0, medium: 0, port: 0, wide: 0, address: 0, long: 0, bytes: 0)

    static func + (lhs: Self, rhs: Self) -> Self {
        Self(
            tiny: lhs.tiny + rhs.tiny, small: lhs.small + rhs.small,
            medium: lhs.medium + rhs.medium, port: lhs.port + rhs.port,
            wide: lhs.wide + rhs.wide, address: lhs.address + rhs.address,
            long: lhs.long + rhs.long, bytes: lhs.bytes + rhs.bytes
        )
    }

    static func - (lhs: Self, rhs: Self) -> Self {
        Self(
            tiny: lhs.tiny - rhs.tiny, small: lhs.small - rhs.small,
            medium: lhs.medium - rhs.medium, port: lhs.port - rhs.port,
            wide: lhs.wide - rhs.wide, address: lhs.address - rhs.address,
            long: lhs.long - rhs.long, bytes: lhs.bytes - rhs.bytes
        )
    }
}

/// The standard library's default `<` subtracts, through `distance(to:)`.
@PropertyLawSuite
// swiftlint:disable:next unused_declaration - referenced only by the @PropertyLawSuite expansion
struct EndToEndDay: Strideable, Sendable {
    let number: Int

    func distance(to other: Self) -> Int { other.number - number }
    func advanced(by days: Int) -> Self { Self(number: number + days) }
}

#if compiler(>=6.2) && os(macOS)
struct ArithmeticOverflowTests {
    /// How an overflow ends a process.
    #if arch(x86_64)
    private static let overflow = ExitTest.Condition.signal(SIGILL)
    #else
    private static let overflow = ExitTest.Condition.signal(SIGTRAP)
    #endif

    /// Why the derived integers are bounded. It runs in a child process, because the trap ends it.
    @Test func unboundedIntegersEndTheTestRun() async {
        await #expect(processExitsWith: Self.overflow) {
            // `try?`, because an error that leaves an exit test ends it with the same signal. A
            // broken law must not pass for an overflow.
            _ = try? await checkMonoidPropertyLaws(
                for: EndToEndMonoid.self,
                using: Gen<Int>.int().map { EndToEndMonoid(count: $0) }
            )
        }
        await #expect(processExitsWith: .success) {
            try await checkMonoidPropertyLaws(
                for: EndToEndMonoid.self,
                using: Gen<Int>.boundedForArithmetic().map { EndToEndMonoid(count: $0) }
            )
        }
    }
}
#endif
