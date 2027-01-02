import Gherkin
import PropertyLawMacroImpl
import SwiftParser
import SwiftSyntax
import SwiftSyntaxMacros

/// What only the features about the kit's own protocols set up.
final class KitDefinedWorld {
    /// The macros that write a test for one of the kit's own protocols.
    private static let macros: [String: any Macro.Type] = [
        "InteractionInvariantTests": InteractionInvariantTestsMacro.self,
        "ValueSemanticTests": ValueSemanticTestsMacro.self,
        "DefensiveCopyTests": DefensiveCopyTestsMacro.self,
        "StableIdentityTests": StableIdentityTestsMacro.self,
    ]

    /// The guard that filters the random actions, by its type's name.
    private(set) var guardName: String?
    private var lastExpansion: AttachedMacro?

    /// Gives the scenario its guard, whose code must be the compiled one.
    func showGuard(_ source: String) throws {
        guard guardName == nil else {
            throw StepFailure("The scenario already has a guard.")
        }
        let name = try KitFixture.typeName(in: source)
        try KitFixtures.named(name).requireSource(source)
        guardName = name
    }

    func attach(_ macro: String, to declaration: String, languageMode: Int = 6) throws {
        guard let implementation = Self.macros[macro] else {
            let known = Self.macros.keys.sorted().map { "@\($0)" }.joined(separator: ", ")
            throw StepFailure("@\(macro) isn't a macro of the kit's own protocols. They are: \(known).")
        }
        let source = Parser.parse(source: declaration)
        try expect(!source.hasError, "The code isn't valid Swift: it doesn't parse.")
        let count = source.statements.count
        try expect(count == 1, "A macro is attached to one declaration, not \(count).")
        lastExpansion = AttachedMacro(macro, implementation, on: declaration, languageMode: languageMode)
    }

    func requireExpansion() throws -> AttachedMacro {
        guard let lastExpansion else {
            throw StepFailure("No macro attached yet: \"When @... is attached to:\" comes before this.")
        }
        return lastExpansion
    }
}
