/// v3.7.0 — kit-defined protocol for **defensive-copy correctness**: the
/// reference-type companion to `ValueSemantic` (pbt-book Chapter 9 §9.3). A
/// class that vends a `copy()` / `clone()` claims that copy is *equal by value*
/// but a *distinct object*, and that mutating the copy does not affect the
/// source. All of it is testable.
///
/// ## The three laws (`checkDefensiveCopyPropertyLaws`)
///
///   - **`copyIsDistinctInstance`** — `x.copyUnderTest() !== x`. Catches the
///     `copy()` that accidentally `return self`s (equal by `==`, but the same
///     object — §9.3.2's defensive-copy bug).
///   - **`copyIsIndependent`** — mutating `x.copyUnderTest()` must not affect
///     `x`. This is the `ValueSemantic` copy-mutate-compare law with the copy
///     operation being `copyUnderTest()` instead of a struct value-copy — it
///     catches a *shallow* copy that shares a mutable reference member.
///     Checked on a fresh probe and on one that has been mutated first, which
///     counts only if `apply` gives equal probes equal results.
///   - **`copyEqualsSource`** — `x.copyUnderTest() == x`. Catches a copy that
///     loses part of the value. Checked on the same two kinds of probe,
///     whether or not equal probes give equal results. An unequal copy is let
///     off only if the source holds something that isn't equal to itself, such
///     as a NaN, and no two of its copies are equal.
///
/// ## Conformance shape
///
/// The conformer describes its mutation surface as a `CaseIterable` enum (as
/// `ValueSemantic` does), plus a deterministic probe and the copy method under
/// test. `apply` takes the target by reference (a class mutates in place — no
/// `inout`):
///
/// ```swift
/// final class Buffer: DefensiveCopy, @unchecked Sendable {
///     enum Mutation: CaseIterable, Sendable {
///         case appendOne
///     }
///
///     private var bytes: [UInt8] = []
///
///     static func == (lhs: Buffer, rhs: Buffer) -> Bool { lhs.bytes == rhs.bytes }
///
///     static func makeProbe() -> Buffer { Buffer() }
///
///     static func apply(_ mutation: Mutation, to target: Buffer) {
///         switch mutation {
///         case .appendOne: target.append(1)
///         }
///     }
///
///     func append(_ byte: UInt8) { bytes.append(byte) }
///
///     func copy() -> Buffer {
///         let copy = Buffer()
///         copy.bytes = bytes
///         return copy
///     }
///
///     func copyUnderTest() -> Buffer { copy() }
/// }
/// ```
///
/// The check needs a `Sendable` type, and Swift doesn't infer that for a class.
/// `@unchecked` also stops the compiler from finding data races on a `Buffer`
/// anywhere else, so it is then up to you that no two tasks use one at the same
/// time. The check never does.
///
/// `makeProbe()` is called repeatedly; **each call must return an equal-valued,
/// independently-constructed instance** (two probes must be `==` and must not
/// share reference-backed storage) — the same contract as `ValueSemantic`.
public protocol DefensiveCopy: AnyObject, Equatable {

    /// The type's mutation surface — one case per mutating operation. Drives the
    /// copy through reachable states + exercises copy-independence.
    associatedtype Mutation: CaseIterable, Sendable

    /// A deterministic base instance (equal-valued + independently constructed).
    static func makeProbe() -> Self

    /// The copy method under test — calls the type's real `copy()` / `clone()`.
    func copyUnderTest() -> Self

    /// Apply one mutation to `target` in place. A class mutates by reference, so
    /// `target` is passed without `inout`.
    static func apply(_ mutation: Mutation, to target: Self)
}
