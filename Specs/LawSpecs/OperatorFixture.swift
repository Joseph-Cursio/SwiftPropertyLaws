import Gherkin
import PropertyBased
import PropertyLawAsync
import PropertyLawKit
import SwiftParser
import SwiftSyntax

/// An operator a feature shows, compiled into this target so that the lifetime laws can be checked on it. The feature
/// must quote its source word for word, as it must a type's: see `KitFixture`.
struct OperatorFixture: Sendable {
    typealias Check = @Sendable (AsyncWorld.Sources, LawCheckOptions) async throws -> [CheckResult]

    let name: String
    /// Whether its work leaves the simulated clock and comes back at once, so that every law fails. On a busy machine
    /// the way back can take longer than the laws wait, and they then miss it: see `AsyncWorld.run(with:)`.
    let comesBack: Bool
    let check: Check
    private let source: KitFixture

    init<Output: AsyncSequence & Sendable>(
        _ name: String,
        comesBack: Bool = false,
        file: String = #filePath,
        applying operation: @escaping @Sendable (LifetimeProbeSource<Int>, LawClock) -> Output
    ) {
        self.name = name
        self.comesBack = comesBack
        source = KitFixture(name, checks: [:], file: file)
        check = { sources, options in
            switch sources {
            case let .always(elements):
                try await checkAsyncLifetimePropertyLaws(
                    for: [Int].self, using: Gen.always(elements), options: options, applying: operation
                )

            case let .drawn(count):
                try await checkAsyncLifetimePropertyLaws(
                    for: [Int].self,
                    using: Gen<Int>.int(in: -100 ... 100).array(of: count),
                    options: options,
                    applying: operation
                )
            }
        }
    }

    /// The operator `code` declares first, once its text is proved to be the compiled one.
    static func shown(_ code: String) throws -> Self {
        let declared = try firstName(in: code)
        let named = KitFixtures.forAsync.filter { $0.name == declared }
        guard let fixture = named.first, named.count == 1 else {
            let count = named.isEmpty ? "No operator is" : "\(named.count) operators are"
            throw StepFailure("""
                \(count) called \(declared): add its source to \
                Specs/LawSpecs/Fixtures/KitFixtures+Async.swift and list it there, once.
                """)
        }
        try fixture.source.requireSource(code)
        return fixture
    }

    /// The name of the first function or type `source` declares.
    private static func firstName(in source: String) throws -> String {
        let names = Parser.parse(source: source).statements.compactMap { statement in
            statement.item.asProtocol(NamedDeclSyntax.self)?.name.text
        }
        guard let first = names.first else {
            throw StepFailure("The code shown declares no operator.")
        }
        return first
    }
}
