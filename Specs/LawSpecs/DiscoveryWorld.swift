import Foundation
import Gherkin
@testable import PropertyLawDiscoveryTool
import SwiftParser

/// A package on disk, in the temporary directory, that a scenario runs the discovery tool on. Its target is `Demo`.
/// The files are written when the tool runs, and deleted with the scenario.
final class DiscoveryWorld {
    private struct File {
        let path: String
        let text: String
    }

    /// Where the tool writes the generated file: the plugin's default for a target named `Demo`.
    static let outputPath = "Tests/DemoTests/PropertyLawTests.generated.swift"

    private let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("LawSpecs-\(UUID().uuidString)")

    private var sources: [File] = []
    private var context: [(module: String, file: File)] = []
    private var lastRun: DiscoveryRun?

    /// What the plugin was given besides the files, such as `--advisory`.
    var flags: [String] = []

    deinit {
        try? FileManager.default.removeItem(at: root)
    }

    /// Adds a file to the target. A second of one name would silently replace the first, so it fails.
    func addSource(_ text: String, named name: String = "Demo.swift") throws {
        let path = "Sources/Demo/\(name)"
        guard !sources.contains(where: { $0.path == path }) else {
            throw StepFailure("The target already has a file \(name).")
        }
        sources.append(File(path: path, text: try Self.parsing(text)))
    }

    /// Adds a file of a module the target depends on.
    func addSource(_ text: String, ofModule module: String) throws {
        let number = context.count { $0.module == module } + 1
        let file = File(path: "Modules/\(module)/File\(number).swift", text: try Self.parsing(text))
        context.append((module, file))
    }

    /// What the tool wrote and printed, running it if no step has. The path of the package is left out of all of it.
    func run() throws -> DiscoveryRun {
        if let lastRun {
            return lastRun
        }
        return try runAgain()
    }

    /// Runs the tool over the files as they are, with whatever the last run left in the generated file.
    @discardableResult
    func runAgain() throws -> DiscoveryRun {
        try expect(!sources.isEmpty, "No source file yet: \"Given the source file:\" comes before this.")
        for file in sources + context.map(\.file) {
            try write(file.text, to: file.path)
        }
        let recorder = OutputRecorder()
        var arguments = ["--target", "Demo", "--output", absolute(Self.outputPath)] + flags
        arguments += ["--source-files"] + sources.map { absolute($0.path) }
        if !context.isEmpty {
            arguments += ["--context-files"] + context.map { "\($0.module)=\(absolute($0.file.path))" }
        }
        try PropertyLawDiscoveryTool.run(arguments: arguments, output: recorder.output)
        let run = DiscoveryRun(
            generated: relative(try read(Self.outputPath)),
            standardOutput: relative(recorder.standardOutput),
            standardError: relative(recorder.standardError)
        )
        lastRun = run
        return run
    }

    /// A file of the package as it is on disk.
    func read(_ path: String) throws -> String {
        try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    /// Writes a file of the package.
    func write(_ text: String, to path: String) throws {
        let url = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data(text.utf8).write(to: url)
    }

    func absolute(_ path: String) -> String {
        root.appendingPathComponent(path).path
    }

    private func relative(_ text: String) -> String {
        text.replacingOccurrences(of: root.path + "/", with: "")
    }

    /// Code that doesn't parse would be read as less than the scenario shows, so it fails.
    static func parsing(_ text: String) throws -> String {
        guard !Parser.parse(source: text).hasError else {
            throw StepFailure("The file isn't valid Swift: it doesn't parse.")
        }
        return text + "\n"
    }
}
