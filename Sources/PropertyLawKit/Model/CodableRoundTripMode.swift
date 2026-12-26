// `@unchecked Sendable`: `PartialKeyPath` is an immutable reference type in
// practice but isn't declared `Sendable` by the standard library. KeyPaths
// passed into `.partial(fields:)` are read-only views into property storage;
// we never mutate them and the array is consumed by reading inside a single
// trial. Safe enough for the Sendable contract under Swift 6 strict
// concurrency until the standard library annotates `PartialKeyPath` itself.

/// How `checkCodablePropertyLaws` compares a value to its round-tripped form
/// (PRD §4.3 Codable table).
///
/// - `.strict` — exact `==` equality.
/// - `.semantic(equivalent:)` — caller-supplied equivalence predicate, for
///   schemas with intentionally lossy representational round-trip
///   (canonicalised dates, normalised whitespace, …).
/// - `.partial(fields:)` — round-trip preserves a named subset of fields, for
///   versioned schemas with default-bearing additions. A field that is
///   `Equatable` is compared with `==`. Any other field, and one that is or
///   holds a NaN, which isn't equal to itself, is compared by the text it
///   prints. Then a loss the text doesn't show is missed, and an unchanged field
///   that prints in another order, such as a `Set` that holds a NaN, is
///   reported. Use `.semantic(equivalent:)` for those, and for a codec that
///   rounds: a `Date` written as seconds since 1970 can lose its last few bits.
public enum CodableRoundTripMode<T: Sendable>: @unchecked Sendable {
    case strict
    case semantic(equivalent: @Sendable (T, T) -> Bool)
    case partial(fields: [PartialKeyPath<T>])

    /// `.semantic` and `.partial` can pass with field-level diffs; `.strict`
    /// can't (any diff is the violation), so near-miss tracking is moot
    /// there.
    var tracksFieldLevelNearMisses: Bool {
        switch self {
        case .strict: return false
        case .semantic, .partial: return true
        }
    }
}
