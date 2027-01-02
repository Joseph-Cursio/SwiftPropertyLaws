import SwiftParser
import SwiftSyntax
import SwiftSyntaxMacros

/// What a macro made of the one declaration it is attached to.
struct AttachedMacro {
    /// The code it wrote beside the declaration. Empty if it wrote none.
    let written: String
    /// What it warned of or refused, in order.
    let messages: [String]
    /// The law checks in the code it wrote.
    var tests: [GeneratedTest] { GeneratedTest.tests(in: written) }

    init(_ name: String, _ implementation: any Macro.Type, on declaration: String, languageMode: Int) {
        let expansion = MacroExpansion(
            of: "@\(name)\n\(declaration)",
            macros: [name: implementation],
            languageMode: languageMode
        )
        written = Parser.parse(source: expansion.expanded).statements
            .dropFirst()
            .map(\.trimmedDescription)
            .joined(separator: "\n\n")
        messages = expansion.diagnostics
    }
}
