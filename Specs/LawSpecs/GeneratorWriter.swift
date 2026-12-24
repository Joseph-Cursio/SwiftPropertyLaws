import Foundation
import Gherkin
import SwiftParser
import SwiftSyntax

/// One of the two parts of the package that write a generator into a test.
enum GeneratorWriter: CaseIterable {
    /// `swift package propertylawcheck discover`, over the scenario's whole target.
    case discovery
    /// `@PropertyLawSuite`, which sees only the type it is on.
    case macro

    /// What a law test draws a type's values from.
    struct Written {
        /// On one line.
        let expression: String
        /// Whether the line is marked as one that won't compile, because no generator was found.
        let isMissing: Bool
    }

    /// As it starts a sentence.
    var name: String {
        switch self {
        case .discovery: "Discovery"
        case .macro: "The macro"
        }
    }

    /// The generator written for `type`, which every one of its tests must share.
    func generator(for type: String, in package: DiscoveryWorld) throws -> Written {
        let source = try text(for: type, in: package)
        let all = GeneratedTest.tests(in: source)
        let expressions = Set(all.filter { $0.type == type }.map(\.generator)).sorted()
        guard let expression = expressions.first else {
            let known = Set(all.map(\.type)).sorted()
            throw StepFailure("\(name) writes no check of \(type). It checks: \(LawSteps.list(known)).")
        }
        try expect(expressions.count == 1, "\(name) makes \(type) in \(expressions.count) ways: \(expressions)")
        let marked = "using: \(type).gen()  // TODO: no generator derived"
        return Written(expression: expression, isMissing: source.contains(marked))
    }

    /// The Swift written: the generated file, or the type with the macro expanded.
    func text(for type: String, in package: DiscoveryWorld) throws -> String {
        switch self {
        case .discovery: try package.run().generated
        case .macro: try Self.expansion(on: type, in: package).expanded
        }
    }

    /// What `@PropertyLawSuite` makes of `type`, given its declaration and nothing else, as the compiler gives it.
    static func expansion(on type: String, in package: DiscoveryWorld) throws -> MacroExpansion {
        _ = try package.run()
        let folder = "Sources/Demo"
        let files = try FileManager.default.contentsOfDirectory(atPath: package.absolute(folder)).sorted()
        let declarations = try files.flatMap { file in
            Parser.parse(source: try package.read("\(folder)/\(file)")).statements.compactMap { statement in
                statement.item.asProtocol(NamedDeclSyntax.self).flatMap { $0 as? any DeclGroupSyntax & NamedDeclSyntax }
            }
        }
        guard let declaration = declarations.first(where: { $0.name.text == type }) else {
            throw StepFailure("No file of the target declares \(type) at the top level, so the macro can't be on it.")
        }
        return .suite(on: declaration.trimmedDescription)
    }
}
