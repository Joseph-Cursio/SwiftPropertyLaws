import Gherkin
import PropertyLawCore

/// The steps of the features about which checks a type gets.
extension LawSteps {
    static func defineCheckSteps(in registry: inout StepRegistry<LawWorld>) throws {
        try defineDeclarationSteps(in: &registry)
        try defineSkippedTypeSteps(in: &registry)
        try defineRegenerationSteps(in: &registry)
        try defineGeneratedFileSteps(in: &registry)
    }

    private static func defineDeclarationSteps(in registry: inout StepRegistry<LawWorld>) throws {
        try registry.define("a type that declares {string}") { world, context in
            let declared = try string(context.arguments[0])
            for name in declared.split(separator: ",").map({ $0.drop(while: \.isWhitespace) }) {
                let isKnown = KnownProtocol.from(typeName: String(name)) != nil
                    || ["Encodable", "Decodable"].contains(name)
                try expect(isKnown, "The kit has no laws for \(name), so its row would say nothing.")
            }
            try declare("struct Sample: \(declared) {}", in: world)
        }
        try registry.define("the type declared as:") { world, context in
            try declare(context.docString().content, in: world)
        }
        try registry.define("the macro and discovery both write the checks {string}") { world, context in
            let declaration = try world.checks.requireDeclaration()
            let expected = try string(context.arguments[0])
            let macro = MacroExpansion.suite(on: declaration).tests
            let discovery = try world.discovery.run().tests
            let (fromMacro, fromDiscovery) = (list(macro.map(\.check)), list(discovery.map(\.check)))
            try expect(
                fromMacro == expected && fromDiscovery == expected,
                "The macro writes \(fromMacro). Discovery writes \(fromDiscovery)."
            )
            try expect(
                macro.map(\.type) == discovery.map(\.type),
                "The macro checks \(list(macro.map(\.type))), but discovery \(list(discovery.map(\.type)))."
            )
        }
        try registry.define("the macro writes no check, and warns {string}") { world, context in
            let expansion = MacroExpansion.suite(on: try world.checks.requireDeclaration())
            let written = list(expansion.tests.map(\.check))
            try expect(expansion.tests.isEmpty, "The macro writes \(written).")
            let start = try string(context.arguments[0])
            let isOnlyWarning = expansion.diagnostics.count == 1
                && expansion.diagnostics.allSatisfy { !start.isEmpty && $0.hasPrefix(start) }
            try expect(isOnlyWarning, "The macro warns: \(list(expansion.diagnostics)).")
        }
    }

    /// Gives the macro and discovery the same declaration.
    private static func declare(_ source: String, in world: LawWorld) throws {
        try world.discovery.addSource(source)
        try world.checks.declare(source)
    }

    private static func defineSkippedTypeSteps(in registry: inout StepRegistry<LawWorld>) throws {
        try registry.define("discovery skips these types:") { world, context in
            let header = ["type", "reason"]
            let expected = try rows(of: context.dataTable(), header: header)
            let actual = try lastRun(of: world).skippedTypes()
            try expectEqual(rows: actual, expected, what: "The skipped types", header: header)
        }
        try registry.define("discovery skips no type") { world, _ in
            let run = try lastRun(of: world)
            let skipped = try run.skippedTypes().map { $0.joined(separator: ": ") }
            try expect(skipped.isEmpty, "It skips \(skipped.joined(separator: "; ")).")
            try expect(!run.namedTypes().isEmpty, "Discovery found no type at all.")
        }
        try registry.define("the generated file names only the types {string}") { world, context in
            let named = list(try lastRun(of: world).namedTypes())
            try expect(named == string(context.arguments[0]), "It names \(named).")
        }
    }
}
