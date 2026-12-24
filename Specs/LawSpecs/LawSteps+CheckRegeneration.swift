import Foundation
import Gherkin

/// The steps of the feature about running discovery again.
extension LawSteps {
    static func defineRegenerationSteps(in registry: inout StepRegistry<LawWorld>) throws {
        try registry.define("discovery has run") { world, _ in
            try expect(world.checks.runs.isEmpty, "Discovery has run already: say that it runs again.")
            world.checks.add(try world.discovery.run())
        }
        try registry.define("discovery runs again") { world, _ in
            try requireFirstRun(of: world)
            world.checks.add(try world.discovery.runAgain())
        }
        try registry.define("the target gains the source file {string}:") { world, context in
            try requireFirstRun(of: world)
            try world.discovery.addSource(context.docString().content, named: string(context.arguments[0]))
        }
        try registry.define("discovery is asked for the extra import {word}") { world, context in
            world.discovery.flags += ["--extra-import", context.arguments[0].text]
        }
        try registry.define("the line {string} is added above the test {word}") { world, context in
            let line = try string(context.arguments[0])
            let test = "    @Test func \(context.arguments[1].text)() async throws {"
            try edit(world) { lines in
                guard let index = lines.firstIndex(of: test) else {
                    throw StepFailure("The generated file has no test \(context.arguments[1].text).")
                }
                lines.insert("    " + line, at: index)
            }
        }
        try registry.define("the line {string} is added at the end of the generated file") { world, context in
            let line = try string(context.arguments[0])
            try edit(world) { $0.append(line) }
        }
        try registry.define("the line {string} in the generated file is changed to {string}") { world, context in
            let (old, new) = (try string(context.arguments[0]), try string(context.arguments[1]))
            try edit(world) { lines in
                let matches = lines.indices.filter { lines[$0].trimmingCharacters(in: .whitespaces) == old }
                try expect(matches.count == 1, "The generated file has \(matches.count) lines \"\(old)\", not one.")
                lines[matches[0]] = lines[matches[0]].prefix(while: \.isWhitespace) + new
            }
        }
    }

    static func defineGeneratedFileSteps(in registry: inout StepRegistry<LawWorld>) throws {
        try registry.define("the generated file is the same as before") { world, _ in
            _ = try lastRun(of: world)
            let (before, after) = try world.checks.requireTwoRuns()
            try expect(!after.tests.isEmpty, "The generated file has no test, so there is nothing to compare.")
            try expectEqual(after.generated, before.generated, what: "The generated file")
        }
        try registry.define("the generated file is:") { world, context in
            let generated = try lastRun(of: world).generated
            try expectEqual(generated, context.docString().content + "\n", what: "The generated file")
        }
        try registry.define("the generated file has these lines together:") { world, context in
            let run = try lastRun(of: world)
            let wanted = try context.docString().content.components(separatedBy: "\n")
            try expect(wanted.contains { !$0.isEmpty }, "The step shows no line.")
            let isThere = run.lines.indices.contains { run.lines[$0...].starts(with: wanted) }
            try expect(isThere, "It doesn't have them. The generated file is:\n\(run.generated)")
        }
        try registry.define("no line of the generated file has {string}") { world, context in
            let run = try lastRun(of: world)
            let text = try string(context.arguments[0])
            let matches = run.lines.filter { $0.contains(text) }
            try expect(!text.isEmpty && !run.tests.isEmpty, "The step has nothing to look for, or the file no test.")
            try expect(matches.isEmpty, "It has: \(matches.joined(separator: "; "))")
        }
        try registry.define("the generated file imports:") { world, context in
            let imports = try lastRun(of: world).lines
                .filter { $0.hasPrefix("import ") || $0.hasPrefix("@testable import ") }
            try expectEqual(
                imports.joined(separator: "\n"),
                context.docString().content,
                what: "The imports"
            )
        }
    }

    /// What the last run wrote, running discovery if no step has. The file must still be as that run left it, or a step
    /// would say that a line the reader has just added isn't there.
    static func lastRun(of world: LawWorld) throws -> DiscoveryRun {
        let run = try world.discovery.run()
        let path = DiscoveryWorld.outputPath
        let root = String(world.discovery.absolute(path).dropLast(path.count))
        let onDisk = try world.discovery.read(path).replacingOccurrences(of: root, with: "")
        try expect(
            onDisk == run.generated,
            "The generated file was edited after the last run: \"When discovery runs again\" comes before this."
        )
        return run
    }

    private static func requireFirstRun(of world: LawWorld) throws {
        try expect(
            !world.checks.runs.isEmpty,
            "Discovery has not run yet: \"Given discovery has run\" comes first."
        )
    }

    /// Changes the generated file as its reader would, by hand.
    private static func edit(_ world: LawWorld, _ change: (inout [String]) throws -> Void) throws {
        try requireFirstRun(of: world)
        let before = try world.discovery.read(DiscoveryWorld.outputPath)
        var lines = before.components(separatedBy: "\n")
        try change(&lines)
        let after = lines.joined(separator: "\n")
        try expect(after != before, "The step changes nothing.")
        try world.discovery.write(after, to: DiscoveryWorld.outputPath)
    }
}
