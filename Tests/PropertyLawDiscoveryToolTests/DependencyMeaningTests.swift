import PropertyLawCore
@testable import PropertyLawDiscoveryTool
import Testing

/// Names that take more than one step to what they mean, and types that only some of the tests need (issue #149).
/// Every shape here was also put through the compiler.
struct DependencyMeaningTests {
    private let order = "struct Order: Equatable { let price: Price }"
    private let shopPrice = "public struct Price: Equatable, Sendable { public init(s: Int) {} }"
    private let bankPrice = "public struct Price: Equatable, Sendable { public init(b: Int) {} }"
    private let made = "Gen<Int>.int().map { Price(s: $0) }.map { Order(price: $0) }"

    // MARK: - Typealiases

    @Test(arguments: [
        ("public typealias Price = Int", "public typealias Price = Int", true),
        ("public typealias Price = [Int]", "public typealias Price = [Int]", true),
        ("public typealias Price = [Int]", "public typealias Price = [String]", false),
        ("public typealias Price = Amount; public struct Amount { public init(a: Int) {} }",
         "public typealias Price = Amount; public struct Amount { public init(a: Int) {} }", false),
        ("public typealias Price = [Amount]; public struct Amount { public init(a: Int) {} }",
         "public typealias Price = [Amount]; public struct Amount { public init(a: Int) {} }", false),
    ])
    func twoAliasesOfOneTypeAreOneName(shop: String, bank: String, isMade: Bool) {
        let map = ScannedPackage.scan(
            target: ["import Shop\nimport Bank\n" + order],
            modules: ["Shop": shop, "Bank": bank]
        )
        #expect(map.generator(of: "Order").hasSuffix("{ Order(price: $0) }") == isMade)
    }

    @Test func twoModulesThatNameOneTypeOfAThirdAgree() {
        let facade = "import Core\npublic typealias Price = Core.Price"
        let map = ScannedPackage.scan(
            target: ["import Shop\nimport Bank\n" + order],
            modules: ["Core": shopPrice, "Shop": facade, "Bank": facade]
        )
        #expect(map.generator(of: "Order") == made)
        #expect(map.imports() == ["import struct Core.Price"])
    }

    @Test func aTypeInsideAnAliasIsThatModules() {
        func cart(_ label: String) -> String {
            "public struct Cart { public struct Line { public init(\(label): Int) {} } }"
        }
        let map = ScannedPackage.scan(
            target: [
                "import Bank\ntypealias Cart = Bank.Cart",
                "import Shop\nstruct Order: Equatable { let line: Cart.Line }",
            ],
            modules: ["Shop": cart("s"), "Bank": cart("b")]
        )
        #expect(!map.generator(of: "Order").contains("s:"))
    }

    // MARK: - A name with its module

    @Test(arguments: [
        "struct Order: Equatable { let price: Shop.Price }",
        "typealias Price = Shop.Price\nORDER\nextension Price: Identifiable { public var id: Int { 1 } }",
        "extension Shop.Price: Identifiable { public var id: Int { 1 } }\nORDER",
    ])
    func aModuleStandsForTheOnesItPassesOn(source: String) {
        let map = ScannedPackage.scan(
            target: ["import Shop\n" + source.replacing("ORDER", with: order)],
            modules: ["Core": shopPrice, "Shop": "@_exported import Core"]
        )
        #expect(map.generator(of: "Order") == made)
        #expect(map.imports() == ["import struct Core.Price"])
    }

    /// Written as `extension Price`, it could be either.
    @Test func anExtensionThatNamesItsModuleIsOfThatModulesType() {
        let map = ScannedPackage.scan(
            target: ["import Shop\nimport Bank\nextension Shop.Price { struct Tag: Equatable { let of: Price } }"],
            modules: ["Shop": shopPrice, "Bank": bankPrice]
        )
        #expect(map.generator(of: "Price.Tag") == "Gen<Int>.int().map { Price(s: $0) }.map { Price.Tag(of: $0) }")
        #expect(map.imports() == ["import struct Shop.Price"])
    }

    @Test func anExtensionOfWhatAModulePassesOnKnowsTheDeclaration() {
        let map = ScannedPackage.scan(
            target: ["import Shop\nextension Shop.Price: Identifiable { public var id: Int { 1 } }"],
            modules: ["Core": shopPrice, "Shop": "@_exported import Core"]
        )
        #expect(map.generator(of: "Price") == "Gen<Int>.int().map { Price(s: $0) }")
    }

    /// Then `Shop.Price` is a type inside that type.
    @Test func aTypeCalledLikeItsModuleComesBeforeTheModule() {
        let map = ScannedPackage.scan(
            target: ["import Shop\nextension Shop.Price: Identifiable { public var id: Int { 1 } }"],
            modules: [
                "Shop": shopPrice + "\n"
                    + "public enum Shop { public struct Price: Sendable { public init(inner: Int) {} } }",
            ]
        )
        #expect(map.entries.map(\.typeName).contains("Shop.Price"))
        #expect(map.generator(of: "Shop.Price") == "Gen<Int>.int().map { Shop.Price(inner: $0) }")
    }

    // MARK: - An extension of another type with the name

    /// The first one is SwiftUI's, which isn't scanned.
    @Test(arguments: [
        "import SwiftUI\nextension Price { static let brand = 3 }",
        "import SwiftUI\nextension Price: Identifiable { public var id: Int { 1 } }",
    ])
    func anExtensionElsewhereDoesNotHideTheType(other: String) {
        let map = ScannedPackage.scan(
            target: [other, "import Shop\n" + order],
            modules: ["Shop": shopPrice]
        )
        #expect(map.generator(of: "Order") == made)
        #expect(map.imports() == ["import struct Shop.Price"])
    }

    /// Each file means its own `Price`, and so does the one that uses it.
    @Test func extensionsOfTwoTypesOfOneNameHideNeither() {
        let map = ScannedPackage.scan(
            target: [
                "import Shop\nextension Price { var half: Int { 1 } }\n" + order,
                "import Bank\nextension Price { var third: Int { 1 } }",
            ],
            modules: ["Shop": shopPrice, "Bank": bankPrice]
        )
        #expect(map.generator(of: "Order") == made)
    }

    // MARK: - What a module passes on

    /// Web passes on `Price`, and nothing else of Core.
    @Test func aNameThatIsPassedOnByItselfIsTheOnlyOne() {
        let map = ScannedPackage.scan(
            target: ["import Web\n" + order, "import Web\nimport Bank\nstruct Bill: Equatable { let tag: Tag }"],
            modules: [
                "Core": shopPrice + "\npublic struct Tag { public init(core: Int) {} }",
                "Web": "@_exported import struct Core.Price", "Bank": "public struct Tag { public init(bank: Int) {} }",
            ]
        )
        #expect(map.generator(of: "Order") == made)
        #expect(map.generator(of: "Bill").contains("Tag(bank: $0)"))
    }

    // MARK: - What only some tests need

    private func twoPrices(_ suppressions: Set<String>, _ conformance: String = ": Equatable") -> ConformanceMap {
        ScannedPackage.scan(
            target: ["import Shop\n" + order, "import Bank\nstruct Bid\(conformance) { let price: Price }"],
            modules: ["Shop": shopPrice, "Bank": bankPrice],
            suppressions: suppressions
        )
    }

    @Test func aTestThatIsTurnedOffIsNotInTheWay() {
        #expect(twoPrices([]).generator(of: "Order") != made)
        #expect(twoPrices(["equatable_Bid"]).generator(of: "Order") == made)
        #expect(twoPrices(["equatable_Bid"]).imports(suppressions: ["equatable_Bid"]) == ["import struct Shop.Price"])
        // One of two checks is left.
        #expect(twoPrices(["hashable_Bid"], ": Hashable, Codable").generator(of: "Order") != made)
    }

    /// Both functions would be called `__genNode`.
    @Test func aTypeWithoutATestLeavesNoFunction() {
        func node(_ label: String) -> String {
            "public struct Node: Sendable { public init(\(label): [Node]) {} }"
        }
        let map = ScannedPackage.scan(
            target: [
                "import Shop\nstruct Order: Equatable { let node: Node }",
                "import Bank\nstruct Draft { let node: Node }",
            ],
            modules: ["Shop": node("s"), "Bank": node("b")]
        )
        #expect(map.recursiveHelpers.map(\.name) == ["__genNode"])
        #expect(map.recursiveHelpers.allSatisfy { $0.declaration.contains("Node(s:") })
    }

    /// `Order` got one before its second parameter failed.
    @Test func twoFunctionsOfOneNameAreNotBothWritten() {
        func node(_ label: String) -> String {
            "public struct Node: Sendable { public init(\(label): [Node]) {} }"
        }
        let map = ScannedPackage.scan(
            target: [
                "import Shop\nstruct Order: Equatable { let node: Node; let other: Widget }",
                "import Bank\nstruct Draft: Equatable { let node: Node }",
            ],
            modules: ["Shop": node("s"), "Bank": node("b")]
        )
        #expect(map.recursiveHelpers.isEmpty)
    }

    /// An `import struct Lab.Character` would hide Swift's in the whole file.
    @Test func aTypeCalledLikeABuiltInOneIsNotImported() {
        let map = ScannedPackage.scan(
            target: "struct Hero: Equatable { let who: Library.Character }",
            library: "public struct Character: Equatable, Sendable { public init(day: Int) {} }"
        )
        #expect(!map.generator(of: "Hero").contains("day:"))
        #expect(map.imports().isEmpty)
    }

    @Test func aTypeInsideOneThatMayBeEitherIsSkipped() {
        let map = ScannedPackage.scan(
            target: [
                "import Shop\nextension Price { struct Tag: Equatable { let n: Int } }",
                "import Bank\nextension Price { struct Note: Equatable { let n: Int } }",
            ],
            modules: ["Shop": shopPrice, "Bank": bankPrice]
        )
        #expect(!map.entries.contains { !$0.conformances.isEmpty })
        #expect(map.skippedTypes.map(\.reason) == Array(repeating: .ambiguous(["Bank", "Shop"]), count: 2))
    }

    // MARK: - A generator in another module

    @Test(arguments: [("import Shop\nimport Mocks\n", true), ("import Shop\n", false)])
    func aGenOfAnotherModuleBringsThatModule(imports: String, isUsed: Bool) {
        let map = ScannedPackage.scan(
            target: [imports + order],
            modules: [
                "Shop": "public struct Price: Equatable, Sendable { public init?(s: Int) {} }",
                "Mocks": "import Shop\nextension Price { public static func gen() -> Int { 1 } }",
            ]
        )
        #expect((map.generator(of: "Order") == "Price.gen().map { Order(price: $0) }") == isUsed)
        #expect(map.imports() == (isUsed ? ["import Mocks", "import struct Shop.Price"] : []))
    }
}
