import PropertyLawMacroImpl
import SwiftDiagnostics
import SwiftIfConfig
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

    /// `languageMode` is that of the target with the source in it.
    init(of source: String, macros: [String: any Macro.Type], languageMode: Int = 6) {
        let file = Parser.parse(source: source)
        let context = BasicMacroExpansionContext(
            sourceFiles: [file: .init(moduleName: "Demo", fullFilePath: "Demo.swift")],
            buildConfiguration: StaticBuildConfiguration(
                languageVersion: VersionTuple(languageMode),
                compilerVersion: VersionTuple(6, 4)
            )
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
