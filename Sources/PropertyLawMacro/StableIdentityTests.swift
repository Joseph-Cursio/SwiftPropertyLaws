/// v3.9.0 — peer macro for a `StableIdentity` conformer: emits a sibling
/// `<TypeName>StableIdentityTests` `@Suite` whose `@Test` calls
/// `checkStableIdentityPropertyLaws(for: Self.self)` (hash / equality invariant
/// under mutation, Ch. 9 §9.3.3). The decoratee's primary declaration must list
/// `StableIdentity`.
///
/// ```swift
/// @StableIdentityTests
/// final class Node: StableIdentity, @unchecked Sendable { /* makeProbe / Mutation / apply / Hashable */ }
/// ```
@attached(peer, names: suffixed(StableIdentityTests))
// swiftlint:disable:next unused_declaration - public macro; clients apply it as an attribute
public macro StableIdentityTests() = #externalMacro(
    module: "PropertyLawMacroImpl",
    type: "StableIdentityTestsMacro"
)
