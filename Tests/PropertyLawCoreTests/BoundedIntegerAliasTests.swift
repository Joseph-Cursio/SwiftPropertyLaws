@testable import PropertyLawCore
import Testing

/// The resolver follows a typealias on a path of its own, which has to carry the range of the type
/// that holds the alias (issue #140). `BoundedIntegerDerivationTests` has the other paths.
@Suite("An alias is bounded in types that do arithmetic, and only there")
struct BoundedIntegerAliasTests {

    private func shape(_ name: String, _ inherited: String, _ member: StoredMember) -> TypeShape {
        TypeShape(
            name: name,
            kind: .struct,
            inheritedTypes: [inherited],
            hasUserGen: false,
            storedMembers: [member]
        )
    }

    /// The alias's own type is looked up again, and has to be told that `Cart` adds.
    @Test("an alias for a type made of integers")
    func aliasForAStruct() {
        let resolver = GeneratorResolver(
            types: [
                shape("Line", "Equatable", StoredMember(name: "amount", typeName: "Int")),
                shape("Cart", "Monoid", StoredMember(name: "row", typeName: "Row")),
            ],
            aliases: ["Row": "Line"],
            integers: .boundedInTypesThatAdd
        )
        #expect(
            resolver.customTypeGenerator(forTypeName: "Cart")?.expression
                == "Gen<Int>.boundedForArithmetic().map { Line(amount: $0) }.map { Cart(row: $0) }"
        )
    }

    /// What was built for an alias is kept, so it has to be kept for each range.
    @Test("one alias is bounded inside a type that adds, and not elsewhere", arguments: [
        ["Coin", "Total", "Coin"], ["Total", "Coin", "Total"],
    ])
    func aliasInATypeThatAdds(asked: [String]) {
        let cents = StoredMember(name: "cents", typeName: "Cents")
        let resolver = GeneratorResolver(
            types: [shape("Total", "Monoid", cents), shape("Coin", "Equatable", cents)],
            aliases: ["Cents": "Int"],
            integers: .boundedInTypesThatAdd
        )
        for type in asked {
            let integer = type == "Total" ? "Gen<Int>.boundedForArithmetic()" : "Gen<Int>.int()"
            #expect(
                resolver.customTypeGenerator(forTypeName: type)?.expression
                    == "\(integer).map { \(type)(cents: $0) }"
            )
        }
    }
}
