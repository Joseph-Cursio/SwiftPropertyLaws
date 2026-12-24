import Foundation
import Gherkin
import PropertyLawKit

/// The steps of the features about what the standard library's laws catch.
extension LawSteps {
    static func defineLawSteps(in registry: inout StepRegistry<LawWorld>) throws {
        try defineLawSetup(in: &registry)
        try defineLawChecks(in: &registry)
        try defineLawOutcomes(in: &registry)
    }

    private static func defineLawSetup(in registry: inout StepRegistry<LawWorld>) throws {
        try registry.define("the value:") { world, context in
            try world.library.show(context.docString().content)
        }
        try registry.define("the codec {string}") { world, context in
            let name = try string(context.arguments[0])
            guard let codec = LibraryCodec(rawValue: name) else {
                let known = LibraryCodec.allCases.map(\.rawValue).joined(separator: ", ")
                throw StepFailure("There is no codec \(name) here. There are: \(known).")
            }
            try requireRoundTrip(in: world)
            world.library.codec = codec
        }
        try registry.define("the round-trip mode {string}") { world, context in
            let mode = try LibraryMode(string(context.arguments[0]))
            try requireRoundTrip(in: world)
            world.library.mode = mode
        }
    }

    private static func defineLawChecks(in registry: inout StepRegistry<LawWorld>) throws {
        try registry.define("the Codable round trip is checked") { world, _ in
            let roundTrip = try requireRoundTrip(in: world)
            try requireNoNumbers(in: world)
            let check = try roundTrip.prepare(world.library.codec, world.library.mode)
            let options = world.kit.options
            await world.kit.record { try await check(options) }
        }
        try registry.define("the {word} laws are checked on {word}") { world, context in
            try requireNoNumbers(in: world)
            let value = try world.library.requireValue(named: context.arguments[1].text)
            let check = try LibraryValue.check(context.arguments[0].text, in: value.checks, of: value.name)
            let options = world.kit.options
            await world.kit.record { try await check(options) }
        }
        try registry.define(
            "the {word} laws are checked on {word} with elementSameResult: floatSameResult"
        ) { world, context in
            try requireNoNumbers(in: world)
            let value = try world.library.requireValue(named: context.arguments[1].text)
            let subject = "\(value.name) with floatSameResult"
            let check = try LibraryValue.check(context.arguments[0].text, in: value.floatChecks, of: subject)
            let options = world.kit.options
            await world.kit.record { try await check(options) }
        }
        try registry.define("the {word} laws are checked on the elements of {word}") { world, context in
            try requireNoNumbers(in: world)
            let value = try world.library.requireValue(named: context.arguments[1].text)
            let subject = "the elements of \(value.name)"
            let check = try LibraryValue.check(context.arguments[0].text, in: value.elementChecks, of: subject)
            let options = world.kit.options
            await world.kit.record { try await check(options) }
        }
    }

    /// The round trip of the scenario's type. A codec or a mode needs one too: any other check would ignore it.
    @discardableResult
    private static func requireRoundTrip(in world: LawWorld) throws -> LibraryRoundTrip {
        guard let fixture = world.kit.fixture else {
            throw StepFailure("No type yet: \"Given the type:\" comes before this.")
        }
        return try LibraryRoundTrip.named(fixture.typeName)
    }

    /// Fails if the scenario gives numbers that its check would not use.
    private static func requireNoNumbers(in world: LawWorld) throws {
        try expect(world.kit.inputs == nil, "The values are the ones shown, so the numbers would go unused.")
    }

    private static func defineLawOutcomes(in registry: inout StepRegistry<LawWorld>) throws {
        try registry.define("the broken laws are {string}") { world, context in
            let expected = try string(context.arguments[0]).components(separatedBy: ", ").sorted()
            let broken = try brokenLaws(of: world.kit.requireRun()).map(\.name)
            try expect(!broken.isEmpty, "No law is broken.")
            try expectEqual(list(broken), list(expected), what: "The broken laws, sorted by name")
        }
        try registry.define("the broken laws are:") { world, context in
            let header = ["law", "tier", "the check"]
            let expected = try rows(of: context.dataTable(), header: header).sorted { $0[0] < $1[0] }
            let broken = try brokenLaws(of: world.kit.requireRun()).map { [$0.name, $0.tier, $0.outcome] }
            try expect(!broken.isEmpty, "No law is broken.")
            try expectEqual(rows: broken, expected, what: "The broken laws, sorted by name", header: header)
        }
        try registry.define("no law is broken") { world, _ in
            let run = try world.kit.requireRun()
            let broken = try brokenLaws(of: run).map(\.name)
            try expect(broken.isEmpty, "These are broken: \(list(broken)).")
            try expect(!run.requireResults().isEmpty, "No law was checked.")
        }
        try registry.define("the near-misses are:") { world, context in
            let header = ["law", "near-miss"]
            let expected = try rows(of: context.dataTable(), header: header)
            try expect(!expected.isEmpty, "The table lists no near-miss.")
            let actual = try world.kit.requireRun().requireResults().flatMap { result in
                Set(result.nearMisses ?? []).sorted().map { [result.protocolLaw, $0] }
            }
            try expectEqual(rows: actual, expected, what: "The near-misses, each once", header: header)
        }
        try registry.define("a suppression can name every law that ran") { world, _ in
            let laws = try world.kit.requireRun().requireResults().map(\.protocolLaw)
            try expect(!laws.isEmpty, "No law was checked.")
            let unknown = laws.filter { !LawIdentifier.isKnownLawName($0) }
            try expect(unknown.isEmpty, "The kit has no LawIdentifier for \(list(unknown)).")
        }
    }

    /// Every law that failed, sorted by name, each once: the kit warns of an inherited law more than once.
    private static func brokenLaws(of run: KitRun) throws -> [BrokenLaw] {
        try expect(run.otherError == nil, "The check threw \(run.thrown ?? "nothing").")
        let thrown = run.violations.map(BrokenLaw.init(thrown:))
        return Set(try thrown + run.warnings.map(BrokenLaw.init(warning:))).sorted { $0.name < $1.name }
    }
}
