import Gherkin
@testable import PropertyLawDiscoveryTool

/// The steps of the features about the discovery command and its advice.
extension LawSteps {
    static func defineAdvisorySteps(in registry: inout StepRegistry<LawWorld>) throws {
        try defineAdvisoryRuns(in: &registry)
        try defineAdviceOutcomes(in: &registry)
        try defineCommandOutcomes(in: &registry)
    }

    private static func defineAdvisoryRuns(in registry: inout StepRegistry<LawWorld>) throws {
        try registry.define("a generated file from before, with these lines:") { world, context in
            try world.discovery.write(context.docString().content + "\n", to: DiscoveryWorld.outputPath)
        }
        try registry.define("discovery runs with {string}") { world, context in
            world.discovery.flags = try flags(string(context.arguments[0]), in: world.discovery)
            try world.discovery.runAgain()
        }
        try registry.define("the command is {string}") { world, context in
            let words = try string(context.arguments[0]).split(separator: " ").map(String.init)
            try expect(words.first == "propertylawcheck", "The command starts with \"propertylawcheck\".")
            world.advisory.command = words
        }
    }

    private static func defineAdviceOutcomes(in registry: inout StepRegistry<LawWorld>) throws {
        try registry.define("discovery prints this advice:") { world, context in
            let advice = try world.discovery.run().standardError
            try expectEqual(advice, context.docString().content + "\n", what: "The advice")
        }
        try registry.define("discovery prints no advice") { world, _ in
            try expect(
                world.discovery.flags.contains { $0.hasPrefix(ToolFlag.advisory.rawValue) },
                "Discovery has not run with a flag about advice."
            )
            let advice = try world.discovery.run().standardError
            try expect(advice.isEmpty, "It prints:\n\(advice)")
        }
        try registry.define("discovery suggests these conformances:") { world, context in
            let header = ["type", "defines", "protocol"]
            let expected = try rows(of: context.dataTable(), header: header)
            try expectEqual(rows: notes(world).conformances, expected, what: "The conformances", header: header)
        }
        try registry.define("discovery suggests no conformance") { world, _ in
            let suggested = try notes(world).conformances.map { "\($0[2]) for \($0[0])" }
            try expect(suggested.isEmpty, "It suggests \(suggested.joined(separator: ", ")).")
        }
        try registry.define("discovery suggests these round trips:") { world, context in
            let header = ["in", "property", "confidence"]
            let expected = try rows(of: context.dataTable(), header: header)
            try expectEqual(rows: notes(world).roundTrips, expected, what: "The round trips", header: header)
        }
        try registry.define("discovery suggests no round trip") { world, _ in
            let suggested = try notes(world).roundTrips.map { "\($0[1]) in \($0[0])" }
            try expect(suggested.isEmpty, "It suggests \(suggested.joined(separator: ", ")).")
        }
        try registry.define("the generated file is the one it writes without {string}") { world, context in
            let left = try flags(string(context.arguments[0]), in: world.discovery)
            let given = world.discovery.flags
            try expect(!left.isEmpty && left.allSatisfy(given.contains), "Discovery has not run with that.")
            let with = try world.discovery.run().generated
            world.discovery.flags.removeAll(where: left.contains)
            let without = try world.discovery.runAgain().generated
            world.discovery.flags = given
            try expect(with == without, "The file differs. With it:\n\(with)\nWithout it:\n\(without)")
        }
    }

    private static func defineCommandOutcomes(in registry: inout StepRegistry<LawWorld>) throws {
        try registry.define("discovery prints this summary:") { world, context in
            let summary = try world.discovery.run().standardOutput
            try expectEqual(summary, context.docString().content + "\n", what: "The summary")
        }
        try registry.define("the summary has the line {string}") { world, context in
            let line = try string(context.arguments[0])
            let summary = try world.discovery.run().standardOutput
            try expect(
                summary.split(separator: "\n").contains { $0.trimmingPrefix(while: \.isWhitespace) == line },
                "The summary is:\n\(summary)"
            )
        }
        try registry.define("the summary lists these types as needing a `gen()`:") { world, context in
            let expected = try rows(of: context.dataTable(), header: ["type"])
            let lines = try world.discovery.run().standardOutput
                .split(separator: "\n")
                .drop { !$0.hasPrefix("  types needing manual gen()") }
            let listed = lines.compactMap { $0.wholeMatch(of: /\s+- (\S+)/).map { [String($0.1)] } }
            let count = lines.first?.firstMatch(of: /\((\d+)\):$/).flatMap { Int($0.1) } ?? 0
            try expect(count == listed.count, "The summary counts \(count) types, and names \(listed.count).")
            try expectEqual(rows: listed, expected, what: "The types", header: ["type"])
        }
        try registry.define("the generated file still has these suppression markers:") { world, context in
            let expected = try rows(of: context.dataTable(), header: ["marker"])
            let markers = try world.discovery.run().generated
                .matches(of: /(?m)^ *\/\/ property-law-suppress:(.*)$/)
                .map { [String($0.1.trimmingPrefix(while: \.isWhitespace))] }
            try expectEqual(rows: markers, expected, what: "The markers", header: ["marker"])
        }
        try registry.define("the file {string} is:") { world, context in
            let path = try string(context.arguments[0])
            _ = try world.discovery.run()
            guard let text = try? world.discovery.read(path) else {
                throw StepFailure("There is no file \(path).")
            }
            try expectEqual(text, context.docString().content + "\n", what: "The file")
        }
        try registry.define("there is no file {string}") { world, context in
            _ = try world.discovery.run()
            let text = try? world.discovery.read(string(context.arguments[0]))
            try expect(text == nil, "There is one:\n\(text ?? "")")
        }
        try registry.define("it stops with the error {string}") { world, context in
            guard let error = try world.advisory.refusal() else {
                throw StepFailure("It doesn't stop: the command can be read.")
            }
            try expectEqual(error, try string(context.arguments[0]), what: "The error")
        }
    }

    /// The notes of a run that was asked for them.
    private static func notes(_ world: LawWorld) throws -> AdviceNotes {
        try expect(
            world.discovery.flags.contains(ToolFlag.advisory.rawValue),
            "Discovery gives advice only when it runs with \"--advisory\"."
        )
        return try AdviceNotes(reading: world.discovery.run().standardError)
    }

    /// The flags in `text`, which the command must take, as the tool gets them: with the whole path of a file.
    private static func flags(_ text: String, in world: DiscoveryWorld) throws -> [String] {
        let words = text.split(separator: " ").map(String.init)
        let parsed = try ParsedArguments(arguments: ["discover"] + words)
        return words.map { $0 == parsed.scaffoldOutputPath ? world.absolute($0) : $0 }
    }
}
