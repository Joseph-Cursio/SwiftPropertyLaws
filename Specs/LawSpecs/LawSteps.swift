import Gherkin

/// The steps the features in Specs/Features use, exactly those Specs/STEPS.md lists. A new phrase goes in both.
enum LawSteps {
    static func registry() throws -> StepRegistry<LawWorld> {
        var registry = StepRegistry<LawWorld>()
        try defineDiscoverySteps(in: &registry)
        try defineCheckSteps(in: &registry)
        try defineGeneratorSteps(in: &registry)
        try defineAdvisorySteps(in: &registry)
        try defineKitSteps(in: &registry)
        try defineVerdictSteps(in: &registry)
        try defineInputSteps(in: &registry)
        try defineLawSteps(in: &registry)
        try defineKitDefinedSteps(in: &registry)
        try defineAsyncSteps(in: &registry)
        try defineOwnTestSteps(in: &registry)
        return registry
    }

    /// The table's rows under its header, which must be `header`.
    static func rows(of table: DataTable, header: [String]) throws -> [[String]] {
        try expect(
            table.header == header,
            "The table's columns are \(header.joined(separator: " and ")), in that order."
        )
        return Array(table.rows.dropFirst())
    }

    static func int(_ argument: ParameterValue) throws -> Int {
        guard case let .int(value) = argument else {
            throw StepFailure("{int} gives a whole number, not \"\(argument.text)\".")
        }
        return value
    }

    static func string(_ argument: ParameterValue) throws -> String {
        guard case let .string(value) = argument else {
            throw StepFailure("{string} gives text in quotes, not \"\(argument.text)\".")
        }
        return value
    }

    /// Items as a feature lists them in one cell: separated by commas, or `none`.
    static func list(_ items: [String]) -> String {
        items.isEmpty ? "none" : items.joined(separator: ", ")
    }
}
