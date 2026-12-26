/// How large the integers in a derived generator may be.
///
/// `Gen<Int>.int()` draws from every `Int`. Two such draws soon add up to more
/// than an `Int` holds, `+` traps, and the test process dies before any law is
/// reported (issue #140). A type that adds therefore needs small integers, and
/// every other type needs the full range, or a bug that only shows in a large
/// value goes unseen.
public enum IntegerRange: Sendable, Hashable {
    /// Every integer is drawn from its whole type.
    ///
    /// The default, because the bounded generator lives in `PropertyLawKit`: a
    /// caller whose generated code doesn't import that can't name it.
    case full
    /// Integers are bounded in a type that does arithmetic and in everything it
    /// is made of, and drawn from their whole type anywhere else. What
    /// `@PropertyLawSuite` and the discovery plugin use.
    case boundedInTypesThatAdd
    /// Every integer is bounded: what `boundedInTypesThatAdd` becomes inside a
    /// type that does arithmetic.
    case bounded

    /// The range for the parts of `shape`, where `self` is the range for
    /// `shape` itself.
    ///
    /// It never widens again on the way in: a price in a cart that adds is
    /// added too, though the price's own type declares only `Equatable`.
    func inside(_ shape: TypeShape) -> Self {
        self == .boundedInTypesThatAdd && shape.doesArithmetic ? .bounded : self
    }
}

public extension TypeShape {
    /// Whether the type declares a protocol whose requirements add, subtract or
    /// multiply its values. See `KnownProtocol.doArithmetic(_:)`.
    var doesArithmetic: Bool {
        KnownProtocol.doArithmetic(KnownProtocol.set(from: inheritedTypes))
    }
}

extension KnownProtocol {
    /// Whether a type that declares `protocols` can be expected to trap on
    /// large integers.
    ///
    /// Asked of the most specific protocols, because two of them rule out what
    /// the protocols they refine suggest:
    /// - **`Semilattice`.** `combine(x, x) == x` holds for `max` and `|`, never
    ///   for `+`, so its integers keep the full range.
    /// - **`FloatingPoint`.** Floating-point arithmetic overflows to infinity
    ///   and doesn't trap. A type that stores a bit pattern in a `UInt32` would
    ///   get nothing but tiny subnormals from a bounded one.
    ///
    /// `Strideable` counts: the standard library's default `<` and `==` for it
    /// subtract, through `distance(to:)`.
    package static func doArithmetic(_ protocols: Set<Self>) -> Bool {
        protocols.isDisjoint(with: [.floatingPoint, .binaryFloatingPoint])
            && !mostSpecific(in: protocols).isDisjoint(with: arithmetic)
    }

    private static let arithmetic: Set<Self> = [
        .additiveArithmetic, .numeric, .signedNumeric,
        .binaryInteger, .signedInteger, .unsignedInteger, .fixedWidthInteger,
        .strideable,
        .semigroup, .monoid, .commutativeMonoid, .group, .ring,
    ]
}
