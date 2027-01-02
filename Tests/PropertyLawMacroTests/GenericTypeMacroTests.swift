@testable import PropertyLawMacroImpl
import SwiftSyntaxMacros
import SwiftSyntaxMacrosTestSupport
import Testing

/// A test can't name a generic type without saying what its parameters are, so
/// no macro writes one (issue #123).
struct GenericTypeMacroTests {

    private static let macros: [String: Macro.Type] = [
        "PropertyLawSuite": PropertyLawSuiteMacro.self,
        "InteractionInvariantTests": InteractionInvariantTestsMacro.self,
        "ValueSemanticTests": ValueSemanticTestsMacro.self,
        "DefensiveCopyTests": DefensiveCopyTestsMacro.self,
        "StableIdentityTests": StableIdentityTestsMacro.self,
    ]

    @Test(arguments: [
        ("PropertyLawSuite", "Equatable"), ("InteractionInvariantTests", "CardinalityInvariant"),
        ("ValueSemanticTests", "ValueSemantic"), ("DefensiveCopyTests", "DefensiveCopy"),
        ("StableIdentityTests", "StableIdentity"),
    ])
    func everyMacroWarnsAndWritesNothing(macro: String, conformance: String) {
        let type = "struct Tagged<Item>: \(conformance) {\n}"
        assertMacroExpansion(
            "@\(macro)\n\(type)",
            expandedSource: type,
            diagnostics: [Self.warning("Tagged is generic", open: "Tagged", line: 1, column: 1)],
            macros: Self.macros
        )
    }

    @Test(arguments: [
        ("struct Basket<Item>", "Basket"), ("enum Shop<Item>", "Shop"), ("extension Array", "Array"),
        ("extension Swift.Dictionary where Key == String", "Dictionary"),
        ("extension Basket where Item: Hashable", "Basket"),
    ])
    func aTypeInsideAnOpenOneGetsNothing(around: String, open: String) {
        assertMacroExpansion(
            "\(around) {\n    @PropertyLawSuite\n    struct Label: Equatable {\n    }\n}",
            expandedSource: "\(around) {\n    struct Label: Equatable {\n    }\n}",
            diagnostics: [
                Self.warning("Label is inside the generic type \(open)", open: open, line: 2, column: 5),
            ],
            macros: Self.macros
        )
    }

    /// Neither a closed type around it nor a `gen()` of its own closes another one.
    @Test func everyTypeAroundItCounts() {
        let inside = "extension Shop {\n    struct Basket<Item> {\n        enum Kind {\n"
        let type = "struct Label<Key>: Equatable {\n"
            + "                static func gen() -> Int where Key == Int {\n                    0\n                }\n"
            + "            }\n"
        assertMacroExpansion(
            inside + "            @PropertyLawSuite\n            " + type + "        }\n    }\n}",
            expandedSource: inside + "            " + type + "        }\n    }\n}",
            diagnostics: [
                Self.warning("Label is inside the generic type Basket", open: "Basket", line: 4, column: 13),
            ],
            macros: Self.macros
        )
    }

    /// It names what the type declares first.
    @Test func aGenericTypeWithNothingToCheckIsToldThat() {
        assertMacroExpansion(
            "@PropertyLawSuite\nstruct Tagged<Item> {\n}",
            expandedSource: "struct Tagged<Item> {\n}",
            diagnostics: [
                DiagnosticSpec(
                    message: PropertyLawDiagnostic.noKnownConformance.message, line: 1, column: 1, severity: .warning
                ),
            ],
            macros: Self.macros
        )
    }

    private static func warning(_ start: String, open: String, line: Int, column: Int) -> DiagnosticSpec {
        DiagnosticSpec(
            message: "\(start), so no test is written. A check has to name a concrete type. "
                + "Write it by hand, with \(open)<…> filled in.",
            line: line,
            column: column,
            severity: .warning
        )
    }
}
