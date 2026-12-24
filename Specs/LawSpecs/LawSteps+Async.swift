import Gherkin
import PropertyLawAsync
import PropertyLawKit

/// The steps of the features about async laws. A single check is also given to `KitWorld`, so the steps every feature
/// about law checks shares say what it did.
extension LawSteps {
    static func defineAsyncSteps(in registry: inout StepRegistry<LawWorld>) throws {
        try defineAsyncSetup(in: &registry)
        try defineAsyncChecks(in: &registry)
        try defineAsyncOutcomes(in: &registry)
        try defineAsyncReplay(in: &registry)
    }

    private static func defineAsyncSetup(in registry: inout StepRegistry<LawWorld>) throws {
        try registry.define("the operator:") { world, context in
            try world.asyncLaws.show(context.docString().content)
        }
        try registry.define("a source that yields {string}") { world, context in
            let text = try string(context.arguments[0])
            let elements = try text.split(separator: ", ", omittingEmptySubsequences: false).map { element in
                guard let number = Int(element) else {
                    throw StepFailure("A source yields whole numbers, such as \"1, 2\", not \"\(text)\".")
                }
                return number
            }
            try world.asyncLaws.read(from: .always(elements))
        }
        try registry.define("sources of {int} to {int} random numbers") { world, context in
            let count = try range(context.arguments)
            try expect(count.lowerBound >= 0, "A source can't yield fewer than 0 numbers.")
            try world.asyncLaws.read(from: .drawn(count))
        }
        try registry.define("the option scheduling is {string}") { world, context in
            world.asyncLaws.options.scheduling = try scheduling(string(context.arguments[0]))
        }
        try registry.define("the option threading is {string}") { world, context in
            let name = try string(context.arguments[0])
            guard let model = [".splitAtHops": ThreadingModel.splitAtHops, ".singleThreaded": .singleThreaded][name]
            else {
                throw StepFailure("There is no threading model \(name).")
            }
            world.asyncLaws.options.threading = model
        }
    }

    private static func defineAsyncChecks(in registry: inout StepRegistry<LawWorld>) throws {
        try registry.define("the operator is checked") { world, _ in
            try await world.asyncLaws.check(seeds: [KitWorld.seed])
            let outcome = try world.asyncLaws.requireRuns()[0].outcome
            try expect(outcome.warnings.isEmpty, "It warned of \(outcome.warnings.joined(separator: "; ")).")
            await world.kit.record {
                if outcome.violations.isEmpty {
                    return try outcome.requireResults()
                }
                throw PropertyLawViolation(results: outcome.violations)
            }
        }
        try registry.define("the operator is checked with each seed from {int} to {int}") { world, context in
            let seeds = try range(context.arguments).map { number in
                Seed(stateA: UInt64(number), stateB: 1, stateC: 2, stateD: 3)
            }
            try await world.asyncLaws.check(seeds: seeds)
        }
        try registry.define("the first run that failed is replayed") { world, _ in
            let scheduling = world.asyncLaws.options.scheduling
            try await world.asyncLaws.replayFirstFailure(scheduling: scheduling)
        }
        try registry.define("the first run that failed is replayed with scheduling {string}") { world, context in
            let other = try scheduling(string(context.arguments[0]))
            try await world.asyncLaws.replayFirstFailure(scheduling: other)
        }
    }

    private static func defineAsyncOutcomes(in registry: inout StepRegistry<LawWorld>) throws {
        try registry.define("these are all the laws checked, and they hold:") { world, context in
            let header = ["law"]
            let expected = try rows(of: context.dataTable(), header: header)
            let results = try world.kit.requireRun().requireResults()
            try expect(results.allSatisfy { $0.outcome == .passed }, "Not every law passed: \(results).")
            try expectEqual(rows: results.map { [$0.protocolLaw] }, expected, what: "The laws", header: header)
        }
        try registry.define("no run fails") { world, _ in
            let runs = try world.asyncLaws.requireRuns()
            let failed = runs.count { !$0.outcome.violations.isEmpty }
            let first = try? world.asyncLaws.requireFailure().report
            try expect(failed == 0, "\(failed) of \(runs.count) runs failed. The first says:\n\(first ?? "")")
        }
        try registry.define("some runs fail, between them for just these laws:") { world, context in
            let header = ["law"]
            let expected = try rows(of: context.dataTable(), header: header)
            let broken = Set(try world.asyncLaws.requireRuns().flatMap { $0.outcome.violations.map(\.protocolLaw) })
            try expect(!broken.isEmpty, "No run failed.")
            let inOrder = AsyncLifetimeLaw.allCases.map { LawIdentifier.asyncLifetime($0).qualifiedName }
                .filter(broken.contains)
            try expectEqual(rows: inOrder.map { [$0] }, expected, what: "The laws", header: header)
        }
        try registry.define("the report of the first run that failed mentions {string}") { world, context in
            let words = try string(context.arguments[0])
            let report = try world.asyncLaws.requireFailure().report
            try expect(report.contains(words), "The report is:\n\(report)")
        }
    }

    private static func defineAsyncReplay(in registry: inout StepRegistry<LawWorld>) throws {
        try registry.define("the replay fails at the same trial, with the same counterexample") { world, _ in
            let replay = try world.asyncLaws.requireReplay()
            try expect(replay.otherError == nil, "The replay threw \(replay.thrown ?? "nothing").")
            let first = try world.asyncLaws.requireFailure().outcome
            let header = ["law", "trials", "counterexample"]
            func rows(_ run: KitRun) -> [[String]] {
                run.violations.map { [$0.protocolLaw, "\($0.trials)", $0.counterexample ?? "none"] }
            }
            try expectEqual(rows: rows(replay), rows(first), what: "The replay", header: header)
        }
        try registry.define("the replay is refused, because it runs in another environment") { world, _ in
            let replay = try world.asyncLaws.requireReplay()
            try expect(
                replay.otherError is ReplayEnvironmentMismatch,
                "The replay threw \(replay.thrown ?? "nothing"), not a ReplayEnvironmentMismatch."
            )
        }
    }

    private static func scheduling(_ name: String) throws -> SchedulingStrategy {
        guard let strategy = [".fifo": SchedulingStrategy.fifo, ".seeded": .seeded][name] else {
            throw StepFailure("There is no scheduling strategy \(name).")
        }
        return strategy
    }
}
