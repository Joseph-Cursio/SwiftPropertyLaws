import Gherkin
import PropertyLawKit

/// The steps of the features about the kit's own protocols.
extension LawSteps {
    private static let caseHeader = ["law", "cases"]
    private static let lawHeader = ["law"]
    private static let checkHeader = ["type", "check"]

    static func defineKitDefinedSteps(in registry: inout StepRegistry<LawWorld>) throws {
        try registry.define("the guard:") { world, context in
            try world.kitDefined.showGuard(context.docString().content)
        }
        try defineSequenceChecks(in: &registry)
        try defineHeldLaws(in: &registry)
        try defineAttachedMacros(in: &registry)
    }

    private static func defineSequenceChecks(in registry: inout StepRegistry<LawWorld>) throws {
        for kind in ["actions", "changes"] {
            let phrase = "the {word} laws are checked on random sequences of {int} to {int} \(kind)"
            try registry.define(phrase) { world, context in
                let check = try sequenceCheck(context.arguments[0].text, in: world)
                let length = try range(Array(context.arguments.dropFirst()))
                try requireSome(kind, upTo: length.upperBound)
                let (guardName, options) = (world.kitDefined.guardName, world.kit.options)
                await world.kit.record { try await check.random(length, guardName, options) }
            }
        }
        try registry.define(
            "the {word} laws are checked on every sequence of up to {int} actions"
        ) { world, context in
            let check = try sequenceCheck(context.arguments[0].text, in: world)
            guard let walk = check.walk else {
                throw StepFailure("The kit can't check \(check.typeName) on every sequence.")
            }
            try expect(world.kitDefined.guardName == nil, "The kit takes no guard when it tries every sequence.")
            let (length, options) = (try int(context.arguments[1]), world.kit.options)
            try requireSome("actions", upTo: length)
            await world.kit.record { try await walk(length, options) }
        }
        try registry.define("the invariant is checked on any state, reachable or not") { world, _ in
            try expect(world.kitDefined.guardName == nil, "The kit takes no guard when it runs no actions.")
            try await world.kit.check("falsifiability", laws: .all)
        }
    }

    private static func defineHeldLaws(in registry: inout StepRegistry<LawWorld>) throws {
        try registry.define("every law holds in every case there is:") { world, context in
            let expected = try rows(of: context.dataTable(), header: caseHeader)
            let rows = try heldLaws(in: world).map { result in
                guard let coverage = result.coverage, coverage.isComplete else {
                    throw StepFailure("\(result.protocolLaw) was checked on random values, not on every case.")
                }
                return [result.protocolLaw, "\(coverage.spaceSize)"]
            }
            try expectEqual(rows: rows, expected, what: "The laws that hold", header: caseHeader)
        }
        try registry.define("every law holds:") { world, context in
            let expected = try rows(of: context.dataTable(), header: lawHeader)
            let rows = try heldLaws(in: world).map { [$0.protocolLaw] }
            try expectEqual(rows: rows, expected, what: "The laws that hold", header: lawHeader)
        }
        // For what the kit should catch and doesn't yet, where nothing says which law will.
        try registry.define("at least one law fails") { world, _ in
            let run = try world.kit.requireRun()
            try expect(run.otherError == nil, "It threw \(run.thrown ?? "nothing").")
            let results = (run.results ?? []) + run.violations
            try expect(
                results.contains(where: \.isViolation),
                "No law failed. It checked \(list(results.map(\.protocolLaw)))."
            )
        }
    }

    private static func defineAttachedMacros(in registry: inout StepRegistry<LawWorld>) throws {
        try registry.define("@{word} is attached to:") { world, context in
            try world.kitDefined.attach(context.arguments[0].text, to: context.docString().content)
        }
        try registry.define("@{word} is attached in Swift {int} mode to:") { world, context in
            let mode = try int(context.arguments[1])
            try expect([5, 6].contains(mode), "Swift has no mode \(mode) that the kit supports: it is 5 or 6.")
            try world.kitDefined.attach(
                context.arguments[0].text,
                to: context.docString().content,
                languageMode: mode
            )
        }
        try registry.define("the macro writes this test:") { world, context in
            let macro = try world.kitDefined.requireExpansion()
            try expectEqual(macro.written, context.docString().content, what: "The code it wrote")
            try expect(macro.messages.isEmpty, "It also said: \(macro.messages.joined(separator: " "))")
        }
        try registry.define("the macro writes these law checks:") { world, context in
            let macro = try world.kitDefined.requireExpansion()
            try expectChecks(context.dataTable(), in: macro)
            try expect(macro.messages.isEmpty, "It also said: \(macro.messages.joined(separator: " "))")
        }
        try registry.define("the macro warns {string}, and writes these law checks:") { world, context in
            let macro = try world.kitDefined.requireExpansion()
            let words = try string(context.arguments[0])
            try expectChecks(context.dataTable(), in: macro)
            try expect(macro.messages.count == 1, "It said \(macro.messages.count) things: \(macro.messages)")
            try expect(macro.messages[0].contains(words), "It said: \(macro.messages[0])")
        }
        try registry.define("the macro writes nothing, and says {string}") { world, context in
            let macro = try world.kitDefined.requireExpansion()
            let words = try string(context.arguments[0])
            try expect(macro.written.isEmpty, "It wrote:\n\(macro.written)")
            try expect(macro.messages.count == 1, "It said \(macro.messages.count) things: \(macro.messages)")
            try expect(macro.messages[0].contains(words), "It said: \(macro.messages[0])")
        }
    }

    /// The checks in what a macro wrote are those of the table, in order.
    private static func expectChecks(_ table: DataTable, in macro: AttachedMacro) throws {
        try expectEqual(
            rows: macro.tests.map { [$0.type, $0.check] },
            rows(of: table, header: checkHeader),
            what: "The checks it wrote",
            header: checkHeader
        )
    }

    private static func sequenceCheck(_ protocolName: String, in world: LawWorld) throws -> SequenceCheck {
        guard let fixture = world.kit.fixture else {
            throw StepFailure("No type yet: \"Given the type:\" comes before this.")
        }
        try expect(
            world.kit.inputs == nil,
            "A check on sequences draws no values of \(fixture.typeName), so the numbers would go unused."
        )
        return try .named(protocolName, for: fixture.typeName)
    }

    /// With no action or change to try, a law would hold for any type.
    private static func requireSome(_ kind: String, upTo length: Int) throws {
        try expect(length > 0, "Sequences without any \(kind) would check nothing.")
    }

    /// The laws of the last check, all of which must have held.
    private static func heldLaws(in world: LawWorld) throws -> [CheckResult] {
        let results = try world.kit.requireRun().requireResults()
        let others = results.filter { $0.outcome != .passed }.map(\.protocolLaw)
        try expect(others.isEmpty, "\(others.joined(separator: ", ")) didn't hold.")
        return results
    }
}
