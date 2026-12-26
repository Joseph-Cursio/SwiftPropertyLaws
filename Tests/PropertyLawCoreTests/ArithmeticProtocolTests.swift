@testable import PropertyLawCore
import Testing

/// Which protocols make a type one that adds, whose derived integers are bounded (issue #140).
/// `BoundedIntegerDerivationTests` has what follows from it.
@Suite("Which protocols do arithmetic")
struct ArithmeticProtocolTests {

    /// Written out rather than asked of `doArithmetic`, so that a protocol added
    /// to `KnownProtocol` fails here until someone decides which kind it is.
    private static let arithmetic: Set<KnownProtocol> = [
        .additiveArithmetic, .numeric, .signedNumeric,
        .binaryInteger, .signedInteger, .unsignedInteger, .fixedWidthInteger,
        .strideable, .semigroup, .monoid, .commutativeMonoid, .group, .ring,
    ]
    private static let notArithmetic: Set<KnownProtocol> = [
        .equatable, .hashable, .comparable, .codable, .setAlgebra,
        .iteratorProtocol, .sequence, .collection, .bidirectionalCollection,
        .randomAccessCollection, .mutableCollection, .rangeReplaceableCollection,
        .rawRepresentable, .losslessStringConvertible, .identifiable, .caseIterable, .stringProtocol,
        .floatingPoint, .binaryFloatingPoint, .semilattice,
    ]

    private func shape(_ inherited: [String]) -> TypeShape {
        TypeShape(name: "Value", kind: .struct, inheritedTypes: inherited, hasUserGen: false)
    }

    @Test("every known protocol is decided", arguments: KnownProtocol.allCases)
    func everyProtocol(_ known: KnownProtocol) {
        #expect(Self.arithmetic.contains(known) != Self.notArithmetic.contains(known), "undecided")
        #expect(
            shape([known.declarationName]).doesArithmetic == Self.arithmetic.contains(known)
        )
    }

    @Test("a protocol beside others is judged with them", arguments: [
        (["Equatable", "Monoid"], true),
        (["Hashable", "AdditiveArithmetic"], true),
        // `max` and `|` are semilattices and `+` never is, whatever else is spelled out.
        (["Semigroup", "Monoid", "CommutativeMonoid", "Semilattice"], false),
        (["Semilattice", "AdditiveArithmetic"], true),
        // Floating-point arithmetic doesn't trap.
        (["Numeric", "FloatingPoint"], false),
        (["Strideable", "FloatingPoint"], false),
        (["Strideable", "BinaryFloatingPoint"], false),
        ([], false),
        (["Codable", "Sendable"], false),
    ])
    func combinations(inherited: [String], isBounded: Bool) {
        #expect(shape(inherited).doesArithmetic == isBounded)
    }
}
