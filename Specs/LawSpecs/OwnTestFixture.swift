import Gherkin
import PropertyLawAsync
import SwiftParser
import SwiftSyntax

/// The body of an async test that a feature shows, compiled into this target so that `withJobOrders` can run it. The
/// feature must quote its source word for word, as it must a type's: see `KitFixture`.
struct OwnTestFixture: Sendable {
    typealias Body = @Sendable (LawClock) async throws -> Void

    let name: String
    /// Whether its work leaves the simulation and comes back at once. On a busy machine the way back can take longer
    /// than a run waits, which then says that the test got stuck: see `OwnTestWorld.run(_:)`.
    let comesBack: Bool
    let body: Body
    private let source: KitFixture

    init(_ name: String, comesBack: Bool = false, file: String = #filePath, body: @escaping Body) {
        self.name = name
        self.comesBack = comesBack
        self.body = body
        source = KitFixture(name, checks: [:], file: file)
    }

    /// The test body `code` declares, once its text is proved to be the compiled one.
    static func shown(_ code: String) throws -> Self {
        let functions = Parser.parse(source: code).statements.compactMap { statement in
            statement.item.as(FunctionDeclSyntax.self)?.name.text
        }
        guard let declared = functions.first, functions.count == 1 else {
            throw StepFailure("The code shown declares \(functions.count) functions, and a test body is one.")
        }
        let named = KitFixtures.ownTests.filter { $0.name == declared }
        guard let fixture = named.first, named.count == 1 else {
            let count = named.isEmpty ? "No test body is" : "\(named.count) test bodies are"
            throw StepFailure("""
                \(count) called \(declared): add its source to \
                Specs/LawSpecs/Fixtures/KitFixtures+OwnTests.swift and list it there, once.
                """)
        }
        try fixture.source.requireSource(code)
        return fixture
    }
}
