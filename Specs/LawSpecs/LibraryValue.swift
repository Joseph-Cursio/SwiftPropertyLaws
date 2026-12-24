import Gherkin
import PropertyLawKit
import SwiftParser
import SwiftSyntax

/// A constant of a standard library type a feature shows, compiled into this target so that its laws can be checked.
struct LibraryValue: Sendable {
    typealias Check = @Sendable (LawCheckOptions) async throws -> [CheckResult]

    let name: String
    /// The checks a scenario can run on the constant itself, by the protocol's name.
    var checks: [String: Check] = [:]
    /// Those checks again, comparing elements with `floatSameResult` instead of `==`.
    var floatChecks: [String: Check] = [:]
    /// The checks a scenario can run on its elements.
    var elementChecks: [String: Check] = [:]

    /// The constant `source` declares, once `source` is proved to be the text that was compiled.
    static func shown(in source: String) throws -> Self {
        let shownName = try constantName(in: source)
        guard let value = all.first(where: { $0.name == shownName }) else {
            throw StepFailure("No value is called \(shownName): add it to Fixtures/LibraryValue+Shown.swift.")
        }
        try KitFixture(shownName, checks: [:], file: file).requireSource(source)
        return value
    }

    /// The name of the one constant `source` declares.
    private static func constantName(in source: String) throws -> String {
        let bindings = Parser.parse(source: source).statements.compactMap { statement in
            statement.item.as(VariableDeclSyntax.self)?.bindings.first?.pattern.as(IdentifierPatternSyntax.self)
        }
        guard bindings.count == 1, let binding = bindings.first else {
            throw StepFailure("The code shown declares \(bindings.count) constants, not one.")
        }
        return binding.identifier.text
    }

    /// Runs the check called `protocolName` out of `known`, which the scenario calls `subject`.
    static func check(_ protocolName: String, in known: [String: Check], of subject: String) throws -> Check {
        guard let check = known[protocolName] else {
            let names = LawSteps.list(known.keys.sorted())
            throw StepFailure("There is no \(protocolName) check of \(subject) here. There is: \(names).")
        }
        return check
    }
}
