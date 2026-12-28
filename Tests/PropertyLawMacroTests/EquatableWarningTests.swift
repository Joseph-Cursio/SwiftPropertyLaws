@testable import PropertyLawMacroImpl
import SwiftDiagnostics
import SwiftParser
import SwiftSyntax
import SwiftSyntaxMacroExpansion
import SwiftSyntaxMacrosTestSupport
import Testing

/// The checks for `Codable`, `Monoid` and a few others need `Equatable`, which
/// their protocols don't ask for. The macro writes them and warns, since an
/// extension it can't see may add the conformance (issue #122).
struct EquatableWarningTests {

    private let notEquatable = PropertyLawDiagnostic.notEquatable(typeName: "", protocols: []).diagnosticID

    @Test func aCodableTypeThatIsNotEquatableIsWarnedAbout() {
        expectWarning("struct Note: Codable", needing: "Codable")
    }

    /// The expected text spells the plural out.
    @Test func theWarningListsEveryCheckThatNeedsIt() {
        #expect(PropertyLawDiagnostic.notEquatable(typeName: "Note", protocols: ["Codable", "Ring"]).message
            == "Note doesn't declare Equatable, which the checks for Codable, Ring need. "
            + "The test compiles only if an extension or a protocol of your own adds it. "
            + "To silence this, declare it here and nowhere else.")
        #expect(PropertyLawDiagnostic.notEquatable(typeName: "Note", protocols: ["Codable"]).message
            == "Note doesn't declare Equatable, which the check for Codable needs. "
            + "The test compiles only if an extension or a protocol of your own adds it. "
            + "To silence this, declare it here and nowhere else.")
    }

    @Test(arguments: [
        "Codable, Identifiable, Sendable", "Codable, Error", "@unchecked Sendable, Codable",
        "Codable, CustomStringConvertible", "Encodable, Decodable", "Codable, Swift.Error", "~Copyable, Codable",
        "Codable, PropertyLawKit.Monoid",
    ])
    func protocolsWithoutEquatableDoNotSilenceIt(clause: String) {
        #expect(warnings(on: "struct Note: \(clause) { static func gen() {} }") == [notEquatable])
    }

    /// `Entity` may refine `Equatable`, and `Base` may be `Equatable`.
    @Test(arguments: [
        "struct Note: Codable, Equatable", "struct Note: Codable, Hashable", "struct Note: Comparable, Codable",
        "struct Note: Codable, SetAlgebra", "struct Note: Entity, Codable", "class Note: Base, Codable",
        "@Value struct Note: Codable", "struct Note: Codable, nonisolated Equatable",
        "struct Note: ValueSemantic, Codable", "struct Note: Codable, Kit.Identifiable",
        "distributed actor Note: Codable", "struct Note: Codable, Swift.Equatable",
        "struct Note: Codable, OptionSet", "struct Note: Identifiable", "struct Note: Sequence",
    ])
    func aTypeThatMayBeEquatableIsNotWarnedAbout(declaration: String) {
        #expect(warnings(on: "\(declaration) { static func gen() {} }").isEmpty)
    }

    /// `Identifiable` is checked too, and doesn't need `Equatable`.
    @Test func onlyTheChecksThatNeedItAreNamed() {
        let messages = diagnostics(on: "struct Note: Codable, Identifiable { static func gen() {} }").map(\.message)
        #expect(messages == [PropertyLawDiagnostic.notEquatable(typeName: "Note", protocols: ["Codable"]).message])
    }

    @Test func anEnumWithoutAssociatedValuesIsEquatableByItself() {
        #expect(warnings(on: "enum Size: String, Codable { case small, large }").isEmpty)
        #expect(warnings(on: "enum Size: Codable { case small, large }").isEmpty)
        #expect(warnings(on: "enum Size: Codable { case small, other(Int) }") == [notEquatable])
        #expect(warnings(on: "enum Size: Codable {\n#if DEBUG\ncase small\n#endif\nstatic func gen() {} }").isEmpty)
    }

    private func expectWarning(_ declaration: String, needing protocolName: String) {
        assertMacroExpansion(
            "@PropertyLawSuite\n\(declaration) {}",
            expandedSource: """
            \(declaration) {}

            struct NotePropertyLawTests {
                @Test func codable_Note() async throws {
                    try await checkCodablePropertyLaws(
                        for: Note.self,
                        using: Gen.always(Note())
                    )
                }
            }
            """,
            diagnostics: [.notEquatable("Note", for: protocolName)],
            macros: ["PropertyLawSuite": PropertyLawSuiteMacro.self]
        )
    }

    private func warnings(on declaration: String) -> [MessageID] {
        diagnostics(on: declaration).map(\.diagnosticID)
    }

    /// What the macro says about one declaration.
    private func diagnostics(on declaration: String) -> [any DiagnosticMessage] {
        let context = BasicMacroExpansionContext()
        let file = Parser.parse(source: declaration)
        guard let decl = file.statements.first?.item.as(DeclSyntax.self) else { return [] }
        _ = try? PropertyLawSuiteMacro.expansion(of: "@PropertyLawSuite", providingPeersOf: decl, in: context)
        return context.diagnostics.map(\.diagMessage)
    }
}
