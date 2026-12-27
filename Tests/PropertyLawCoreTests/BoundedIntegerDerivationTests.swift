@testable import PropertyLawCore
import Testing

/// Issue #140: the derived generator of a type that adds drew from every `Int`,
/// so `+` overflowed and the trap ended the test run before a law was reported.
/// Its integers are bounded now. Every other type keeps the full range, because
/// bounding it would hide a bug that only shows in a large value.
@Suite("Integers are bounded in types that do arithmetic, and only there")
struct BoundedIntegerDerivationTests {

    private static let integers = [
        "Int", "Int8", "Int16", "Int32", "Int64", "UInt", "UInt8", "UInt16", "UInt32", "UInt64",
    ]

    private func shape(
        _ name: String,
        _ inherited: [String],
        _ members: [(String, String)] = [],
        initializers: [InitializerSignature] = []
    ) -> TypeShape {
        TypeShape(
            name: name,
            kind: .struct,
            inheritedTypes: inherited,
            hasUserGen: false,
            storedMembers: members.map { StoredMember(name: $0.0, typeName: $0.1) },
            hasUserInit: !initializers.isEmpty,
            initializers: initializers
        )
    }

    private func expression(
        for shape: TypeShape,
        integers: IntegerRange = .boundedInTypesThatAdd
    ) -> String {
        GeneratorExpressionEmitter.expression(
            typeName: shape.name,
            strategy: DerivationStrategist.strategy(for: shape, integers: integers)
        )
    }

    /// What `type` is made from when the discovery plugin derives it.
    private func expression(
        for type: String,
        among shapes: [TypeShape],
        aliases: [String: String] = [:]
    ) throws -> String {
        let resolver = GeneratorResolver(types: shapes, aliases: aliases, integers: .boundedInTypesThatAdd)
        let shape = try #require(shapes.first { $0.name == type })
        return GeneratorExpressionEmitter.expression(
            typeName: type,
            strategy: DerivationStrategist.strategy(
                for: shape,
                resolve: resolver.resolve(within: type),
                integers: .boundedInTypesThatAdd
            )
        )
    }

    // MARK: - Which integers

    @Test("every fixed-width integer has a bounded generator", arguments: integers)
    func everyInteger(_ type: String) {
        let bounded = "Gen<\(type)>.boundedForArithmetic().map { Value(part: $0) }"
        #expect(expression(for: shape("Value", ["AdditiveArithmetic"], [("part", type)])) == bounded)
        #expect(
            expression(for: shape("Value", ["AdditiveArithmetic"], [("part", "Swift.\(type)")])) == bounded
        )
        let plain = expression(for: shape("Value", ["Equatable"], [("part", type)]))
        #expect(plain == "Gen<\(type)>.\(type.lowercased())().map { Value(part: $0) }")
    }

    @Test("nothing but an integer changes", arguments: ["Bool", "String", "Double", "Float", "Character", "Date"])
    func notAnInteger(_ type: String) {
        let members = [("part", type)]
        #expect(
            expression(for: shape("Value", ["Monoid"], members))
                == expression(for: shape("Value", ["Equatable"], members))
        )
    }

    @Test("an integer inside another type is bounded", arguments: [
        ("Int?", "Gen<Int>.boundedForArithmetic().optional"),
        ("Optional<Int>", "Gen<Int>.boundedForArithmetic().optional"),
        ("[Int8]", "Gen<Int8>.boundedForArithmetic().array(of: 0...8)"),
        ("Array<Int>", "Gen<Int>.boundedForArithmetic().array(of: 0...8)"),
        ("ArraySlice<Int>", "Gen<Int>.boundedForArithmetic().array(of: 0...8).map { $0[...] }"),
        ("Set<UInt>", "Gen<UInt>.boundedForArithmetic().set(ofAtMost: 0...8)"),
        ("[[Int?]]", "Gen<Int>.boundedForArithmetic().optional.array(of: 0...8).array(of: 0...8)"),
        (
            "[Int: UInt16]",
            "zip(Gen<Int>.boundedForArithmetic(), Gen<UInt16>.boundedForArithmetic()).dictionary(ofAtMost: 0...8)"
        ),
        (
            "Dictionary<Bool, Int>",
            "zip(Gen<Bool>.bool(), Gen<Int>.boundedForArithmetic()).dictionary(ofAtMost: 0...8)"
        ),
        ("unichar", "Gen<UInt16>.boundedForArithmetic()"),
        ("Foundation.unichar", "Gen<UInt16>.boundedForArithmetic()"),
    ])
    func composites(type: String, generator: String) {
        #expect(
            expression(for: shape("Value", ["Monoid"], [("part", type)]))
                == "\(generator).map { Value(part: $0) }"
        )
        #expect(!expression(for: shape("Value", ["Equatable"], [("part", type)])).contains("bounded"))
    }

    // MARK: - However the type is made

    @Test("a struct made through its own init")
    func initializers() {
        let one = InitializerSignature(parameters: [InitializerParameter(label: "cents", typeName: "Int")])
        let many = InitializerSignature(parameters: [InitializerParameter(label: "all", typeName: "[Int]")])
        #expect(
            expression(for: shape("Money", ["Monoid"], initializers: [one]))
                == "Gen<Int>.boundedForArithmetic().map { Money(cents: $0) }"
        )
        // The array form is preferred over the single element, and is derived apart from it.
        #expect(
            expression(for: shape("Money", ["Monoid"], initializers: [one, many]))
                == "Gen<Int>.boundedForArithmetic().array(of: 0...8).map { Money(all: $0) }"
        )
    }

    @Test("an enum whose case carries an integer")
    func enumPayload() {
        let payload = InitializerParameter(label: nil, typeName: "Int")
        let change = TypeShape(
            name: "Change", kind: .enum, inheritedTypes: ["Semigroup"], hasUserGen: false,
            enumCases: [EnumCase(name: "by", associatedValues: [payload])]
        )
        #expect(expression(for: change) == "Gen<Int>.boundedForArithmetic().map { Change.by($0) }")
    }

    @Test("a member keeps its raw type beside the bounded generator")
    func rawTypeIsKept() {
        let spec = MemberSpec(name: "count", rawType: .int, integers: .bounded)
        #expect(spec.rawType == .int)
        #expect(spec.generatorExpression == "Gen<Int>.boundedForArithmetic()")
    }

    // MARK: - Types made of other types

    private var shop: [TypeShape] {
        [
            shape("Line", ["Equatable"], [("amount", "Int")]),
            shape("Cart", ["Monoid"], [("line", "Line")]),
            shape("Order", ["Equatable"], [("line", "Line")]),
            shape("Price", ["AdditiveArithmetic"], [("cents", "Int")]),
            shape("Receipt", ["Equatable"], [("number", "Int"), ("total", "Price"), ("line", "Line")]),
        ]
    }

    /// `Line` declares only `Equatable`, and `Cart` adds what is in it. `Order` holds the same
    /// `Line` and doesn't add, so one resolver must give both answers, in either order.
    @Test("one type is bounded inside a type that adds, and not elsewhere", arguments: [
        ["Cart", "Order", "Cart"], ["Order", "Cart", "Order"],
    ])
    func nestedInATypeThatAdds(asked: [String]) {
        let resolver = GeneratorResolver(types: shop, integers: .boundedInTypesThatAdd)
        for type in asked {
            let integer = type == "Cart" ? "Gen<Int>.boundedForArithmetic()" : "Gen<Int>.int()"
            #expect(
                resolver.customTypeGenerator(forTypeName: type)?.expression
                    == "\(integer).map { Line(amount: $0) }.map { \(type)(line: $0) }"
            )
        }
    }

    /// `Price` may well do arithmetic in `==`, which `Receipt`'s laws call. The receipt's own
    /// integers, and those of `Line`, keep the full range.
    @Test("a type that adds is bounded inside one that doesn't")
    func nestedTypeThatAdds() throws {
        #expect(
            try expression(for: "Receipt", among: shop) == """
                zip(Gen<Int>.int(), Gen<Int>.boundedForArithmetic().map { Price(cents: $0) }, \
                Gen<Int>.int().map { Line(amount: $0) })
                .map { Receipt(number: $0.0, total: $0.1, line: $0.2) }
                """
        )
    }

    /// `Line` adds nothing itself. It is bounded because `Cart` adds it, however deep `Cart` is.
    @Test("so are the parts of a type that adds inside one that doesn't")
    func partsOfANestedTypeThatAdds() throws {
        let wallet = shape("Wallet", ["Equatable"], [("cart", "Cart")])
        #expect(
            try expression(for: "Wallet", among: shop + [wallet]) == """
                Gen<Int>.boundedForArithmetic().map { Line(amount: $0) }.map { Cart(line: $0) }\
                .map { Wallet(cart: $0) }
                """
        )
    }

    /// `resolve(within:)` has to know that its scope adds. The strategist gets only a closure.
    @Test("the parts of the type being checked are bounded with it")
    func partsOfTheRoot() throws {
        #expect(
            try expression(for: "Cart", among: shop)
                == "Gen<Int>.boundedForArithmetic().map { Line(amount: $0) }.map { Cart(line: $0) }"
        )
    }

    @Test("an alias for an integer")
    func alias() throws {
        let shapes = [
            shape("Total", ["Monoid"], [("cents", "Cents")]),
            shape("Coin", ["Equatable"], [("cents", "Cents")]),
        ]
        #expect(
            try expression(for: "Total", among: shapes, aliases: ["Cents": "Int"])
                == "Gen<Int>.boundedForArithmetic().map { Total(cents: $0) }"
        )
        #expect(
            try expression(for: "Coin", among: shapes, aliases: ["Cents": "Int"])
                == "Gen<Int>.int().map { Coin(cents: $0) }"
        )
    }

    /// A file can need `Node` both ways, so its two helpers can't share a name.
    @Test("a type that contains itself gets one helper for each range")
    func recursion() {
        let resolver = GeneratorResolver(
            types: [
                shape("Node", ["Equatable"], [("size", "Int"), ("children", "[Node]")]),
                shape("Disk", ["Monoid"], [("root", "Node")]),
            ],
            integers: .boundedInTypesThatAdd
        )
        #expect(
            resolver.customTypeGenerator(forTypeName: "Disk")?.expression
                == "__boundedGenNode(4).map { Disk(root: $0) }"
        )
        #expect(resolver.customTypeGenerator(forTypeName: "Node")?.expression == "__genNode(4)")
        let helpers = resolver.supportingDeclarations
        #expect(helpers.count == 2)
        #expect(helpers.first?.contains("func __genNode(") == true)
        #expect(helpers.first?.contains("bounded") == false)
        #expect(helpers.last?.contains("func __boundedGenNode(") == true)
        #expect(helpers.last?.contains("__boundedGenNode(budget - 1).array(of: 0...2)") == true)
        #expect(helpers.last?.contains("Gen<Int>.int()") == false)
        #expect(resolver.isRecursive("Node"))
    }

    @Test("a gen() of the user's own is used as it is")
    func userGenerator() throws {
        let price = TypeShape(name: "Price", kind: .struct, inheritedTypes: ["Monoid"], hasUserGen: true)
        let cart = shape("Cart", ["Monoid"], [("price", "Price")])
        #expect(try expression(for: "Cart", among: [price, cart]) == "Price.gen().map { Cart(price: $0) }")
    }

    // MARK: - Other callers

    /// `boundedForArithmetic()` lives in `PropertyLawKit`, which the stubs of
    /// SwiftInferProperties' `verify` don't import, so it has to be asked for.
    @Test("a caller that doesn't ask keeps the full range")
    func fullIsTheDefault() {
        let cart = shape("Cart", ["Monoid"], [("total", "Int")])
        let full = "Gen<Int>.int().map { Cart(total: $0) }"
        #expect(
            GeneratorExpressionEmitter.expression(
                typeName: "Cart", strategy: DerivationStrategist.strategy(for: cart)
            ) == full
        )
        #expect(
            GeneratorResolver(types: [cart]).customTypeGenerator(forTypeName: "Cart")?.expression == full
        )
        #expect(DerivationStrategist.composedGenerator(forTypeName: "Int")?.expression == "Gen<Int>.int()")
    }

    @Test("a scaffolded gen() is bounded too")
    func scaffold() throws {
        let cart = shape("Cart", ["Monoid"], [("total", "Int"), ("widget", "Widget")])
        let stub = try #require(ScaffoldEmitter.stub(for: cart, integers: .boundedInTypesThatAdd))
        #expect(stub.contains("zip(Gen<Int>.boundedForArithmetic(), <#Generator<Widget>#>)"))
    }
}
