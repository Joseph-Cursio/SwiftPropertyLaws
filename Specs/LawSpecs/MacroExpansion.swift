import PropertyLawMacroImpl
import SwiftDiagnostics
import SwiftParser
import SwiftSyntax
import SwiftSyntaxMacroExpansion
import SwiftSyntaxMacros

/// What the package's macros make of some Swift source.
struct MacroExpansion {
    /// The source with every macro expanded.
    let expanded: String
    /// What the macros warned of, in order.
    let diagnostics: [String]

    /// The law tests in the expansion.
    var tests: [GeneratedTest] { GeneratedTest.tests(in: expanded) }

    init(of source: String, macros: [String: any Macro.Type]) {
        let file = Parser.parse(source: source)
        let context = BasicMacroExpansionContext(
            sourceFiles: [file: .init(moduleName: "Demo", fullFilePath: "Demo.swift")]
        )
        expanded = file.expand(
            macros: macros
        ) { node in
            BasicMacroExpansionContext(sharingWith: context, lexicalContext: [node])
        }
        .description
        diagnostics = context.diagnostics.map(\.message)
    }

    /// `source` with `@PropertyLawSuite` on the declaration it starts with.
    static func suite(on source: String) -> Self {
        Self(of: "@PropertyLawSuite\n\(source)", macros: ["PropertyLawSuite": PropertyLawSuiteMacro.self])
    }
}
