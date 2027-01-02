/// v3.9.0 — peer macro for a `DefensiveCopy` conformer: emits a sibling
/// `<TypeName>DefensiveCopyTests` `@Suite` whose `@Test` calls
/// `checkDefensiveCopyPropertyLaws(for: Self.self)` (distinctness, independence
/// and equality, Ch. 9 §9.3.2). The decoratee's primary declaration must list `DefensiveCopy`.
///
/// ```swift
/// @DefensiveCopyTests
/// final class Buffer: DefensiveCopy, @unchecked Sendable { /* makeProbe / copyUnderTest / Mutation / apply / == */ }
/// ```
@attached(peer, names: suffixed(DefensiveCopyTests))
// swiftlint:disable:next unused_declaration - public macro; clients apply it as an attribute
public macro DefensiveCopyTests() = #externalMacro(
    module: "PropertyLawMacroImpl",
    type: "DefensiveCopyTestsMacro"
)
