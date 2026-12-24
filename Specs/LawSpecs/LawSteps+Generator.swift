import Gherkin

/// The steps of the features about generators.
extension LawSteps {
    static func defineGeneratorSteps(in registry: inout StepRegistry<LawWorld>) throws {
        try defineMadeFrom(in: &registry)
        try defineNotMade(in: &registry)
        try defineGeneratedFile(in: &registry)
    }

    private static func defineMadeFrom(in registry: inout StepRegistry<LawWorld>) throws {
        let phrases: [(phrase: String, writers: [GeneratorWriter])] = [
            ("discovery and the macro both make {word} from:", GeneratorWriter.allCases),
            ("discovery makes {word} from:", [.discovery]),
            ("the macro makes {word} from:", [.macro]),
        ]
        for (phrase, writers) in phrases {
            try registry.define(phrase) { world, context in
                let type = context.arguments[0].text
                let expected = try context.docString().content
                for writer in writers {
                    let written = try writer.generator(for: type, in: world.discovery)
                    try expect(!written.isMissing, "\(writer.name) finds no generator for \(type).")
                    try expectSameCode(written.expression, expected, what: "What \(writer.name) makes \(type) from")
                }
            }
        }
        try registry.define("what discovery makes {word} from uses no undeclared variable") { world, context in
            let type = context.arguments[0].text
            let expression = try GeneratorWriter.discovery.generator(for: type, in: world.discovery).expression
            // It is one expression, so it declares no variable itself.
            let variables = GeneratorNames(in: expression).variables.sorted()
            try expect(variables.isEmpty, "Nothing declares \(list(variables)), which it uses: \(expression)")
        }
        try registry.define("neither discovery nor the macro makes every {word} the same") { world, context in
            let type = context.arguments[0].text
            for writer in GeneratorWriter.allCases {
                let written = try writer.generator(for: type, in: world.discovery)
                try expect(
                    !written.expression.hasPrefix("Gen.always("),
                    "\(writer.name) makes every \(type) the same: \(written.expression)"
                )
            }
        }
    }

    private static func defineNotMade(in registry: inout StepRegistry<LawWorld>) throws {
        let phrases: [(phrase: String, writers: [GeneratorWriter])] = [
            ("neither discovery nor the macro can make {word}", GeneratorWriter.allCases),
            ("discovery can't make {word}", [.discovery]),
            ("the macro can't make {word}", [.macro]),
        ]
        for (phrase, writers) in phrases {
            try registry.define(phrase) { world, context in
                let type = context.arguments[0].text
                for writer in writers {
                    let written = try writer.generator(for: type, in: world.discovery)
                    try expect(written.isMissing, "\(writer.name) makes \(type) from \(written.expression)")
                }
            }
        }
        try registry.define("the macro's warning about {word} says {string}") { world, context in
            let type = context.arguments[0].text
            let words = try string(context.arguments[1])
            let warnings = try GeneratorWriter.expansion(on: type, in: world.discovery).diagnostics
            try expect(!warnings.isEmpty, "The macro warns of nothing about \(type).")
            try expect(
                !words.isEmpty && warnings.contains { $0.contains(words) },
                "The macro warns: \(warnings.joined(separator: "\n"))"
            )
        }
        try registry.define("discovery's summary says:") { world, context in
            let printed = trimmedLines(of: try world.discovery.run().standardOutput)
            let wanted = trimmedLines(of: try context.docString().content)
            let isThere = !wanted.isEmpty && printed.indices.contains { start in
                printed[start...].starts(with: wanted)
            }
            try expect(isThere, "The summary is:\n\(printed.joined(separator: "\n"))")
        }
    }

    private static func defineGeneratedFile(in registry: inout StepRegistry<LawWorld>) throws {
        try registry.define("the line for {word} that discovery and the macro both write is:") { world, context in
            let type = context.arguments[0].text
            let expected = try context.docString().content
            for writer in GeneratorWriter.allCases {
                let lines = trimmedLines(of: try writer.text(for: type, in: world.discovery))
                    .filter { $0.hasPrefix("using: ") && $0.contains(type) }
                try expectEqual(lines, [expected], what: "The line \(writer.name) writes")
            }
        }
        try registry.define("the generated file imports {word}") { world, context in
            let module = context.arguments[0].text
            let imports = trimmedLines(of: try world.discovery.run().generated)
                .filter { $0.hasPrefix("import ") || $0.hasPrefix("@testable import ") }
            try expect(
                imports.contains("import \(module)"),
                "It has only these imports: \(list(imports))."
            )
        }
        try registry.define("the generated file declares every function its generators call") { world, _ in
            let functions = GeneratorNames(in: try world.discovery.run().generated)
            try expect(!functions.called.isEmpty, "Its generators call no function, so there is none to declare.")
            let missing = functions.called.subtracting(functions.declared).sorted()
            try expect(missing.isEmpty, "It calls \(list(missing)) without declaring it.")
        }
    }

    /// Spaces and line breaks don't count: the macro lays its code out in its own way, `0 ... 8` for `0...8`.
    private static func expectSameCode(_ actual: String, _ expected: String, what: String) throws {
        if actual.filter({ !$0.isWhitespace }) != expected.filter({ !$0.isWhitespace }) {
            try expectEqual(actual, expected, what: what)
        }
    }

    private static func trimmedLines(of text: String) -> [String] {
        text.split(separator: "\n").map { String($0.trimmingPrefix { $0 == " " }) }
    }
}
