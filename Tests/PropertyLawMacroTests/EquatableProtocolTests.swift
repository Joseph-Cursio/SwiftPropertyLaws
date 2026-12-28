import PropertyLawCore
import PropertyLawKit
import Testing

/// `namesWithoutEquatable` was written by hand. These tests ask the compiler
/// about the kit's own protocols, which are the ones that can change here.
struct EquatableProtocolTests {

    /// Each function compiles only if its protocol refines `Equatable`.
    @Test func theProtocolsThatRefineItAreNotListed() {
        func needsEquatable<Value: Equatable>(_ type: Value.Type) -> String { "\(type)" }
        func valueSemantic<Value: ValueSemantic>(_ type: Value.Type) -> String { needsEquatable(type) }
        func defensiveCopy<Value: DefensiveCopy>(_ type: Value.Type) -> String { needsEquatable(type) }
        func stableIdentity<Value: StableIdentity>(_ type: Value.Type) -> String { needsEquatable(type) }
        let names = ["ValueSemantic", "DefensiveCopy", "StableIdentity"]
        #expect(KnownProtocol.namesWithoutEquatable.isDisjoint(with: names))
    }

    /// A type that conforms to all of these isn't `Equatable`.
    @Test func theProtocolsThatDoNotAreListed() {
        #expect(!(Bare.self is any Equatable.Type))
        #expect(KnownProtocol.namesWithoutEquatable.isSuperset(of: [
            "Semigroup", "Monoid", "CommutativeMonoid", "Group", "Semilattice", "Ring",
        ]))
    }

    private struct Bare: Semilattice, Group, Ring {
        static let identity = Self()
        static let zero = Self()
        static let one = Self()

        static func combine(_: Self, _: Self) -> Self { Self() }
        static func inverse(_: Self) -> Self { Self() }
        static func add(_: Self, _: Self) -> Self { Self() }
        static func multiply(_: Self, _: Self) -> Self { Self() }
        static func negate(_: Self) -> Self { Self() }
    }
}
