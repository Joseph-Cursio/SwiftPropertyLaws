@testable import PropertyLawMacroImpl
import SwiftSyntaxMacros
import SwiftSyntaxMacrosTestSupport
import Testing

/// Attached to something that isn't a type, each macro that writes tests writes
/// nothing and gives an error. The error named `@PropertyLawSuite` whichever
/// macro it was (issue #196). `@Discoverable` is left out, as it goes on functions.
struct NonTypeDeclarationTests {

    private static let macros: [String: Macro.Type] = [
        "PropertyLawSuite": PropertyLawSuiteMacro.self,
        "InteractionInvariantTests": InteractionInvariantTestsMacro.self,
        "ValueSemanticTests": ValueSemanticTestsMacro.self,
        "DefensiveCopyTests": DefensiveCopyTestsMacro.self,
        "StableIdentityTests": StableIdentityTestsMacro.self,
    ]

    @Test(arguments: macros.keys.sorted(), ["func draw() {\n}", "extension Sketch {\n}"])
    func theErrorNamesTheMacroThatWasAttached(name: String, declaration: String) {
        assertMacroExpansion(
            "@\(name)\n\(declaration)",
            expandedSource: declaration,
            diagnostics: [
                DiagnosticSpec(
                    message: "@\(name) must decorate a struct, class, enum, or actor.",
                    line: 1,
                    column: 1,
                    severity: .error
                ),
            ],
            macros: Self.macros
        )
    }
}
