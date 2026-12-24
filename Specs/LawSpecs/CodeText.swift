import Foundation
import SwiftParser
import SwiftSyntax

/// Code as text that two places can be compared by.
enum CodeText {
    /// Lines without trailing spaces, and without blank lines, which a doc string and a source file may differ in.
    static func lines(of text: String) -> [String] {
        text.split(separator: "\n")
            .map { line in String(line.reversed().drop(while: \.isWhitespace).reversed()) }
            .filter { !$0.isEmpty }
    }

    /// What each trailing closure in a file holds, by the line its call starts on.
    static func closures(inFile file: String) throws -> [Int: [String]] {
        let tree = Parser.parse(source: try String(contentsOfFile: file, encoding: .utf8))
        let finder = ClosureFinder(converter: SourceLocationConverter(fileName: file, tree: tree))
        finder.walk(tree)
        return finder.bodies
    }
}
