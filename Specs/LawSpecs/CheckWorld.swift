import Foundation
import Gherkin
import SwiftParser
import SwiftSyntax

/// What only the features about which checks a type gets set up.
final class CheckWorld {
    /// The one declaration that the macro is attached to and that discovery finds in the target.
    private(set) var declaration: String?

    /// Every run of discovery that a step asked for, in order.
    private(set) var runs: [DiscoveryRun] = []

    /// Gives the scenario its declaration. It must be one type and nothing else, because the macro sees only that.
    func declare(_ source: String) throws {
        try expect(declaration == nil, "The scenario already has a type.")
        let items = Parser.parse(source: source).statements.map(\.item)
        let isOneType = items.count == 1 && items.allSatisfy { item in
            item.is(StructDeclSyntax.self) || item.is(EnumDeclSyntax.self)
                || item.is(ClassDeclSyntax.self) || item.is(ActorDeclSyntax.self)
        }
        try expect(isOneType, "The code must declare one type, and nothing beside it.")
        declaration = source
    }

    func requireDeclaration() throws -> String {
        guard let declaration else {
            throw StepFailure("No type yet: \"Given the type declared as:\" comes before this.")
        }
        return declaration
    }

    func add(_ run: DiscoveryRun) {
        runs.append(run)
    }

    /// The generated files of the last two runs.
    func requireTwoRuns() throws -> (before: DiscoveryRun, after: DiscoveryRun) {
        guard let after = runs.last, let before = runs.dropLast().last else {
            throw StepFailure("Discovery has not run twice: \"When discovery runs again\" comes before this.")
        }
        return (before, after)
    }
}

// What the features about discovery read from one run.
extension DiscoveryRun {
    /// The generated file, a line each.
    var lines: [String] {
        generated.components(separatedBy: "\n")
    }

    /// The types that the header of the file lists as skipped, with the reasons. The summary must list the same.
    func skippedTypes() throws -> [[String]] {
        let header = try Self.skipped(in: lines, title: "// Detected but skipped", item: "//   - ")
        let summary = try Self.skipped(
            in: standardOutput.components(separatedBy: "\n"),
            title: "  detected but skipped",
            item: "    - "
        )
        try expect(header == summary, "The file's header lists \(header), but the summary lists \(summary).")
        return header
    }

    /// The types the generated file names in any way: with a suite, with a comment instead of one, or as skipped.
    func namedTypes() throws -> [String] {
        let commented = lines
            .filter { $0.hasPrefix("// ") && ($0.hasSuffix(" (primary)") || $0.hasSuffix(" (extension)")) }
            .compactMap { $0.dropFirst("// ".count).components(separatedBy: " — ").first }
        return try commented + skippedTypes().map { $0[0] }
    }

    private static func skipped(in lines: [String], title: String, item: String) throws -> [[String]] {
        guard let start = lines.firstIndex(where: { $0.hasPrefix(title) }) else {
            return []
        }
        let types = lines[(start + 1)...]
            .prefix { $0.hasPrefix(item) }
            .map { line in
                let parts = line.dropFirst(item.count).components(separatedBy: ": ")
                return [parts[0], parts.dropFirst().joined(separator: ": ")]
            }
        try expect(lines[start].hasSuffix("(\(types.count)):"), "It lists \(types.count) types under: \(lines[start])")
        return types
    }
}
