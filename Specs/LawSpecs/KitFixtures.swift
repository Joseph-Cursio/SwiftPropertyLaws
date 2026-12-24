import Gherkin

/// Every type the features show.
enum KitFixtures {
    static let all = forVerdict + forInput + forLaw + forKitDefined

    static func named(_ name: String) throws -> KitFixture {
        let named = all.filter { $0.typeName == name }
        guard let fixture = named.first else {
            throw StepFailure("""
                No fixture is called \(name): add its source to Specs/LawSpecs/Fixtures and list it in KitFixtures.
                """)
        }
        try expect(named.count == 1, "\(named.count) fixtures are called \(name).")
        return fixture
    }
}
