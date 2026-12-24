import Gherkin
import PropertyLawKit

/// The steps every feature about law checks shares.
extension LawSteps {
    private static let lawHeader = ["law", "tier"]

    static func defineKitSteps(in registry: inout StepRegistry<LawWorld>) throws {
        try defineKitSetup(in: &registry)
        try registry.define("the {word} laws are checked") { world, context in
            try await world.kit.check(context.arguments[0].text, laws: .all)
        }
        try registry.define("the {word} laws are checked without the inherited ones") { world, context in
            try await world.kit.check(context.arguments[0].text, laws: .ownOnly)
        }
        try defineKitOutcomes(in: &registry)
    }

    private static func defineKitSetup(in registry: inout StepRegistry<LawWorld>) throws {
        try registry.define("the type:") { world, context in
            try world.kit.show(context.docString().content)
        }
        try registry.define("values made from random numbers from {int} to {int}") { world, context in
            try world.kit.make(from: .drawn(range(context.arguments)))
        }
        try registry.define("a value made from every number from {int} to {int}") { world, context in
            try world.kit.make(from: .every(range(context.arguments)))
        }
        try registry.define("a budget of {int} trials") { world, context in
            world.kit.options.budget = .custom(trials: try int(context.arguments[0]))
        }
        try registry.define("strict enforcement") { world, _ in
            world.kit.options.enforcement = .strict
        }
    }

    private static func defineKitOutcomes(in registry: inout StepRegistry<LawWorld>) throws {
        try registry.define("the check throws, naming these laws:") { world, context in
            let expected = try rows(of: context.dataTable(), header: lawHeader)
            try expect(!expected.isEmpty, "The table names no law: \"the check throws nothing\" says that.")
            let run = try world.kit.requireRun()
            try expect(run.otherError == nil, "It threw \(run.thrown ?? "nothing").")
            try expectEqual(
                rows: run.violations.map { [$0.protocolLaw, tier($0.tier)] },
                expected,
                what: "The laws it threw for",
                header: lawHeader
            )
        }
        try registry.define("the check throws nothing") { world, _ in
            let thrown = try world.kit.requireRun().thrown
            try expect(thrown == nil, "It threw \(thrown ?? "nothing").")
        }
        try registry.define("no law is warned about") { world, _ in
            let run = try world.kit.requireRun()
            try expect(run.otherError == nil, "It checked no law, as it threw \(run.thrown ?? "nothing").")
            try expect(run.warnings.isEmpty, "It warned: \(run.warnings.joined(separator: "\n")).")
        }
        try registry.define("the counterexample to {string} is {string}") { world, context in
            let law = try string(context.arguments[0])
            try expectEqual(
                counterexample(to: law, in: world.kit.requireRun()),
                string(context.arguments[1]),
                what: "The counterexample to \(law)"
            )
        }
        // For a counterexample that holds something a run can't repeat, such as a hash value.
        try registry.define("the counterexample to {string} mentions {string}") { world, context in
            let law = try string(context.arguments[0])
            let words = try string(context.arguments[1])
            let actual = try counterexample(to: law, in: world.kit.requireRun())
            try expect(actual.contains(words), "The counterexample to \(law) is: \(actual)")
        }
    }

    static func range(_ arguments: [ParameterValue]) throws -> ClosedRange<Int> {
        let (low, high) = (try int(arguments[0]), try int(arguments[1]))
        guard low <= high else {
            throw StepFailure("\(low) to \(high) holds no number: the smaller one comes first.")
        }
        return low ... high
    }

    /// A tier as the README names it.
    static func tier(_ tier: StrictnessTier) -> String {
        switch tier {
        case .strict: "Strict"
        case .conventional: "Conventional"
        case .heuristic: "Heuristic"
        }
    }

    private static func counterexample(to law: String, in run: KitRun) throws -> String {
        let results = (run.results ?? []) + run.violations
        guard let result = results.first(where: { $0.protocolLaw == law }) else {
            let known = results.map(\.protocolLaw).joined(separator: ", ")
            throw StepFailure("There is no result for \(law). There are: \(known).")
        }
        guard let counterexample = result.counterexample else {
            throw StepFailure("\(law) didn't fail, so it has no counterexample.")
        }
        return counterexample
    }
}
