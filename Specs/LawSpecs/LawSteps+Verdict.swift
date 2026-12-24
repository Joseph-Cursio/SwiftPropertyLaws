import Gherkin
import PropertyLawKit

/// The steps of the features about failures, suppressions and replay.
extension LawSteps {
    private static let resultHeader = ["law", "result"]
    private static let warningHeader = ["law", "tier"]

    static func defineVerdictSteps(in registry: inout StepRegistry<LawWorld>) throws {
        try defineSuppressionSteps(in: &registry)
        try defineResultSteps(in: &registry)
        try defineReportSteps(in: &registry)
        try defineWarningSteps(in: &registry)
        try defineStandardTypeSteps(in: &registry)
        try defineReplaySteps(in: &registry)
        try defineShrinkSteps(in: &registry)
    }

    private static func defineSuppressionSteps(in registry: inout StepRegistry<LawWorld>) throws {
        try registry.define("the law {string} is skipped because {string}") { world, context in
            world.kit.options.suppressions.append(
                .skip(try law(context.arguments[0]), reason: try string(context.arguments[1]))
            )
        }
        try registry.define("the law {string} is an intentional violation because {string}") { world, context in
            world.kit.options.suppressions.append(
                .intentionalViolation(try law(context.arguments[0]), reason: try string(context.arguments[1]))
            )
        }
    }

    private static func defineResultSteps(in registry: inout StepRegistry<LawWorld>) throws {
        try registry.define("the check returns these results:") { world, context in
            let expected = try rows(of: context.dataTable(), header: resultHeader)
            let results = try world.kit.requireRun().requireResults()
            try expectEqual(
                rows: results.map { [$0.protocolLaw, outcome($0.outcome)] },
                expected,
                what: "The results",
                header: resultHeader
            )
        }
        try registry.define("the law {string} ran {int} trials") { world, context in
            let name = try string(context.arguments[0])
            try expectEqual(
                result(for: name, in: world.kit.requireRun()).trials,
                int(context.arguments[1]),
                what: "The trials of \(name)"
            )
        }
        // The condition of a law such as "if x == y, then ...".
        try registry.define("the condition of {string} held in {int} of {int} trials") { world, context in
            let name = try string(context.arguments[0])
            let result = try result(for: name, in: world.kit.requireRun())
            guard let applications = result.applications else {
                throw StepFailure("\(name) has no condition, so nothing counts how often it held.")
            }
            try expectEqual(
                "\(applications) of \(result.trials)",
                "\(int(context.arguments[1])) of \(int(context.arguments[2]))",
                what: "How often the condition of \(name) held"
            )
        }
    }

    private static func defineReportSteps(in registry: inout StepRegistry<LawWorld>) throws {
        try registry.define("the report on {string} reads:") { world, context in
            let name = try string(context.arguments[0])
            try expectEqual(
                report(on: name, in: world.kit.requireRun()),
                context.docString().content,
                what: "The report on \(name)"
            )
        }
        try registry.define("the report on {string} doesn't mention {string}") { world, context in
            let name = try string(context.arguments[0])
            let words = try string(context.arguments[1])
            let report = try report(on: name, in: world.kit.requireRun())
            try expect(!report.contains(words), "The report on \(name) mentions \"\(words)\":\n\(report)")
        }
    }

    private static func defineWarningSteps(in registry: inout StepRegistry<LawWorld>) throws {
        try registry.define("the check only warns about these laws:") { world, context in
            let run = try world.kit.requireRun()
            try expect(run.thrown == nil, "It also threw \(run.thrown ?? "nothing").")
            try expectWarnings(of: run, toBe: context.dataTable())
        }
        try registry.define("the check also warns about these laws:") { world, context in
            let run = try world.kit.requireRun()
            try expect(!run.violations.isEmpty, "It threw for no law, so the warnings are all it reported.")
            try expectWarnings(of: run, toBe: context.dataTable())
        }
    }

    private static func expectWarnings(of run: KitRun, toBe table: DataTable) throws {
        let expected = try rows(of: table, header: warningHeader)
        try expect(!expected.isEmpty, "The table names no law: \"no law is warned about\" says that.")
        try expectEqual(
            rows: run.warnings.map(lawAndTier),
            expected,
            what: "The laws it warned about",
            header: warningHeader
        )
    }

    /// The law and tier of a warning, which starts `<law> failed at <tier> tier`. The Swift Testing of Swift 6.4
    /// writes the tier's name with a dot before it; an older one may not.
    private static func lawAndTier(of warning: String) throws -> [String] {
        let words = warning.split(whereSeparator: \.isWhitespace).prefix(4).map(String.init)
        guard words.count == 4, words[1] == "failed", words[2] == "at",
              let tier = StrictnessTier(rawValue: String(words[3].drop { $0 == "." }))
        else {
            throw StepFailure("The kit warned of something other than a law: \(warning)")
        }
        return [words[0], self.tier(tier)]
    }

    /// The result of the one law called `name`, whether the check returned it or threw it.
    static func result(for name: String, in run: KitRun) throws -> CheckResult {
        let results = (run.results ?? []) + run.violations
        let named = results.filter { $0.protocolLaw == name }
        guard let result = named.first, named.count == 1 else {
            let known = list(results.map(\.protocolLaw))
            throw StepFailure("There are \(named.count) results for \(name), not one. The results are for: \(known).")
        }
        return result
    }

    /// What the error the check threw says about the law called `name`.
    static func report(on name: String, in run: KitRun) throws -> String {
        guard run.violations.contains(where: { $0.protocolLaw == name }) else {
            throw StepFailure("The check threw no error about \(name). It threw \(run.thrown ?? "nothing").")
        }
        return PropertyLawViolation(results: [try result(for: name, in: run)]).description
    }

    /// A law by the name results give it, `<protocol>.<law>`. It needn't be one the kit has.
    private static func law(_ argument: ParameterValue) throws -> LawIdentifier {
        let name = try string(argument)
        let parts = name.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 2, !parts.contains("") else {
            throw StepFailure("A law is named as in \"Equatable.symmetry\", not \"\(name)\".")
        }
        return LawIdentifier(protocolName: parts[0], lawName: parts[1])
    }

    private static func outcome(_ outcome: CheckResult.Outcome) -> String {
        switch outcome {
        case .passed: "passed"
        case .failed: "failed"
        case let .suppressed(reason): "skipped: \(reason)"
        case let .expectedViolation(reason, _): "expected violation: \(reason)"
        }
    }
}
