import Foundation
import Gherkin
import SwiftParser
import SwiftSyntax

/// A type a feature shows, compiled into this target so that its laws can be checked. `file` holds its source, which
/// the feature must quote word for word: see `requireSource(_:)`.
struct KitFixture: Sendable {
    let typeName: String
    let file: String
    /// The checks a scenario can run on it, by the protocol's name.
    let checks: [String: KitCheck]

    init(_ typeName: String, checks: [String: KitCheck], file: String = #filePath) {
        self.typeName = typeName
        self.checks = checks
        self.file = file
    }

    /// Fails unless `shown`, the code in the feature, is in the fixture's own source file line for line, so a feature
    /// can't show one type while its scenario checks another.
    func requireSource(_ shown: String) throws {
        let source = Self.lines(of: try String(contentsOfFile: file, encoding: .utf8))
        let wanted = Self.lines(of: shown)
        let isThere = !wanted.isEmpty && source.indices.contains { start in
            source[start...].starts(with: wanted)
        }
        let fileName = URL(fileURLWithPath: file).lastPathComponent
        try expect(isThere, "The code shown isn't \(typeName) as \(fileName) has it: the two must be the same text.")
    }

    /// Lines without trailing spaces, and without blank lines, which a doc string and a source file may differ in.
    private static func lines(of text: String) -> [String] {
        text.split(separator: "\n")
            .map { line in String(line.reversed().drop(while: \.isWhitespace).reversed()) }
            .filter { !$0.isEmpty }
    }

    /// The name of the first type `source` declares.
    static func typeName(in source: String) throws -> String {
        let declarations = Parser.parse(source: source).statements.compactMap { statement in
            statement.item.asProtocol(NamedDeclSyntax.self).flatMap { $0 as? any DeclGroupSyntax & NamedDeclSyntax }
        }
        guard let first = declarations.first else {
            throw StepFailure("The code shown declares no type.")
        }
        return first.name.text
    }
}
