import Gherkin
import PropertyLawKit

/// The steps of the features about where a law's inputs come from.
extension LawSteps {
    static func defineInputSteps(in registry: inout StepRegistry<LawWorld>) throws {
        try defineInputSetup(in: &registry)
        try defineInputOutcomes(in: &registry)
    }

    private static func defineInputSetup(in registry: inout StepRegistry<LawWorld>) throws {
        try registry.define("the space:") { world, context in
            try world.inputs.show(context.docString().content)
        }
        try registry.define("every pair of draws compared") { world, _ in
            try pair(.everyPairOfDraws, in: world)
        }
        try registry.define("each draw compared with the {int} before it") { world, context in
            let window = try int(context.arguments[0])
            try expect(window > 0, "Each draw is compared with at least the one before it.")
            try pair(.recentDraws(window: window), in: world)
        }
        try registry.define("this check runs:") { world, context in
            let source = try context.docString().content
            let check = try ShownCode.matching(source, among: InputCode.checks)
            try requireNoOptions(in: world)
            if let type = world.kit.fixture?.typeName {
                try expect(source.contains(type), "The code doesn't use \(type), the type the scenario shows.")
            }
            await world.kit.record(check.body)
        }
    }

    private static func defineInputOutcomes(in registry: inout StepRegistry<LawWorld>) throws {
        try registry.define("its cases are, in order:") { world, context in
            try expectEqual(
                rows: world.inputs.requireSpace().requireAddresses().map { [$0] },
                rows(of: context.dataTable(), header: ["case"]),
                what: "The space's cases",
                header: ["case"]
            )
        }
        try registry.define("each law's result is:") { world, context in
            let table = try context.dataTable()
            let header = table.header ?? []
            try expect(header.first == "law", "The table's first column is law.")
            let columns = try header.map { try resultColumn($0) }
            let run = try world.kit.requireRun()
            let results = run.results ?? run.violations
            try expect(!results.isEmpty, "The check gave no results. It threw \(run.thrown ?? "nothing").")
            try expectEqual(
                rows: results.map { result in columns.map { $0(result) } },
                Array(table.rows.dropFirst()),
                what: "The results",
                header: header
            )
        }
        try registry.define("the failure reads:") { world, context in
            try expectEqual(
                failure(in: world.kit.requireRun()),
                context.docString().content,
                what: "The failure"
            )
        }
        try registry.define("the failure gives the seed to replay it with") { world, _ in
            let run = try world.kit.requireRun()
            let text = try failure(in: run)
            for result in failed(in: run) {
                try expect(
                    text.contains("Replay with seed: \(result.seed)"),
                    "It doesn't give the seed of \(result.protocolLaw). It reads:\n\(text)"
                )
            }
        }
        try registry.define("the check stops with the error {string}") { world, context in
            let run = try world.kit.requireRun()
            guard let error = run.otherError else {
                throw StepFailure("It stopped with no such error. It threw \(run.thrown ?? "nothing").")
            }
            try expectEqual(String(describing: error), string(context.arguments[0]), what: "The error")
        }
    }

    /// Shown code passes its own options and values, so any the scenario set would go unused.
    private static func requireNoOptions(in world: LawWorld) throws {
        let (options, usual) = (world.kit.options, KitWorld().options)
        try expect(
            world.kit.inputs == nil
                && options.budget == usual.budget
                && options.enforcement == usual.enforcement
                && options.equalValuePairing == usual.equalValuePairing
                && options.suppressions == usual.suppressions
                && options.seed == usual.seed
                && options.expectedReplayEnvironment == nil,
            "The code says its own values and options, so the ones given before it would go unused."
        )
    }

    private static func pair(_ pairing: EqualValuePairing, in world: LawWorld) throws {
        try expect(
            world.kit.options.equalValuePairing == .independent,
            "The scenario already says which draws are compared."
        )
        world.kit.options.equalValuePairing = pairing
    }

    /// What a column of `each law's result is:` says of a result.
    private static func resultColumn(_ name: String) throws -> (CheckResult) -> String {
        switch name {
        case "law": \.protocolLaw
        case "result": { outcome($0.outcome) }
        case "tier": { tier($0.tier) }
        case "trials": { String($0.trials) }

        case "covered": { result in
            result.coverage.map { "\($0.casesRun) of \($0.spaceSize)" } ?? "unknown"
        }

        case "applied": { result in result.applications.map(String.init) ?? "always" }
        case "pairs compared": { result in result.pairedDraws.map { String($0.pairs) } ?? "none" }

        default:
            throw StepFailure("""
                No column is called "\(name)". There are: law, result, tier, trials, covered, applied, pairs compared.
                """)
        }
    }

    private static func outcome(_ outcome: CheckResult.Outcome) -> String {
        switch outcome {
        case .passed: "passes"
        case .failed: "fails"
        case .suppressed: "skipped"
        case .expectedViolation: "fails as expected"
        }
    }

    private static func failed(in run: KitRun) -> [CheckResult] {
        (run.results ?? []).filter(\.isViolation) + run.violations
    }

    /// The kit's report on every law that failed.
    private static func failure(in run: KitRun) throws -> String {
        let failed = failed(in: run)
        try expect(!failed.isEmpty, "No law failed.")
        return PropertyLawViolation(results: failed).description
    }
}
