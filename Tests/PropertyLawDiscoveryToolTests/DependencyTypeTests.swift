import PropertyLawCore
@testable import PropertyLawDiscoveryTool
import Testing

/// A test reaches a dependency's type only through its module, and only what
/// is public in it (issue #149). Every shape here was also put through the
/// compiler.
struct DependencyTypeTests {
    private let price = "public struct Price: Equatable, Sendable { public let cents: Int; "
        + "public init(cents: Int) { self.cents = cents } }"
    private let order = "struct Order: Equatable { let price: Price }"
    private let noInitializer = "no public initializer that a test could call"
    private let madeOrder = "Gen<Int>.int().map { Price(cents: $0) }.map { Order(price: $0) }"

    // MARK: - Only what is public

    @Test func aPublicInitializerIsUsedAndTheModuleImported() {
        let map = ScannedPackage.scan(target: order, library: price)
        #expect(map.generator(of: "Order") == madeOrder)
        #expect(map.imports() == ["import struct Library.Price"])
    }

    @Test(arguments: [
        "public struct Price { public let cents: Int }",
        "public struct Price {}",
        "public struct Price { public let cents: Int; init(cents: Int) { self.cents = cents } }",
        "public struct Price { public let cents: Int; @_spi(X) public init(cents: Int) { self.cents = cents } }",
        "public struct Price { public let cents: Int; @MainActor public init(cents: Int) { self.cents = cents } }",
        "public struct Price { let a: Int; @available(*, unavailable) public init(a: Int) { self.a = a } }",
        "public struct Price { public let cents: Int; package init(cents: Int) { self.cents = cents } }",
        "struct Price { public let cents: Int; public init(cents: Int) { self.cents = cents } }",
        "@_spi(X) public struct Price { let cents: Int; public init(cents: Int) { self.cents = cents } }",
    ])
    func whatTheTestCannotCallIsNotCalled(declaration: String) {
        let map = ScannedPackage.scan(target: order, library: declaration)
        #expect(map.generator(of: "Order").contains("`price: Price`"))
        #expect(map.imports().isEmpty)
    }

    /// The compiler would stop at the assertion for most values, whichever of
    /// the two the test calls.
    @Test func aPublicInitializerThatPassesOnToOneWithAPreconditionIsNotCalled() {
        let map = ScannedPackage.scan(target: order, library: """
            public struct Price {
                let cents: Int
                init(checked cents: Int) { precondition(cents > 0); self.cents = cents }
                public init(cents: Int) { self.init(checked: cents) }
            }
            """)
        #expect(map.generator(of: "Order").contains("`price: Price`"))
    }

    @Test func aPackageTypeIsMadeByItsPackageInitializer() {
        let map = ScannedPackage.scan(
            target: order,
            library: "package struct Price { let cents: Int; package init(cents: Int) { self.cents = cents } }"
        )
        #expect(map.generator(of: "Order") == madeOrder)
    }

    @Test func anEnumIsMadeOfItsPublicCases() {
        let map = ScannedPackage.scan(target: order, library: """
            public enum Price: Equatable, Sendable {
                case free
                @_spi(X) case hidden
                @available(*, unavailable) case old
                case paid(Int)
            }
            """)
        #expect(map.generator(of: "Order").contains("Price.free"))
        #expect(map.generator(of: "Order").contains("Price.paid"))
        #expect(!map.generator(of: "Order").contains("hidden"))
        #expect(!map.generator(of: "Order").contains("old"))
    }

    @Test(arguments: [("static func gen", false), ("public static func gen", true)])
    func onlyAPublicGenIsCalled(signature: String, isCalled: Bool) {
        let map = ScannedPackage.scan(
            target: order,
            library: "public struct Price { \(signature)() -> Int { 1 } }"
        )
        #expect(map.generator(of: "Order").contains("Price.gen()") == isCalled)
    }

    @Test func theTargetMayAddAGenToADependencysType() {
        let map = ScannedPackage.scan(
            target: order + "\nextension Price: Identifiable { static func gen() -> Int { 1 } }",
            library: "public struct Price: Sendable {}"
        )
        #expect(map.generator(of: "Order") == "Price.gen().map { Order(price: $0) }")
        #expect(map.generator(of: "Price") == "Price.gen()")
    }

    @Test func theReasonForATypeOfItsOwnNamesTheModule() {
        let map = ScannedPackage.scan(
            target: "extension Price: Equatable {}",
            library: "public struct Price: Sendable { public let cents: Int }"
        )
        #expect(map.generator(of: "Price").contains("its declaration in `Library` has \(noInitializer)"))
        #expect(PropertyLawDiscoveryTool.todoCategory(for: .todo(reason: map.generator(of: "Price")))
            == "dependency's type with no public init")
    }

    // MARK: - Access that is written around a declaration

    @Test func aPublicExtensionMakesWhatItHoldsPublic() {
        let map = ScannedPackage.scan(target: "struct Order: Equatable { let item: Shop.Item }", library: """
            public enum Shop {}
            public extension Shop { struct Item { public init(a: Int) {} } }
            """)
        #expect(map.generator(of: "Order").contains("Shop.Item(a: $0)"))
    }

    @Test func aTypeIsNoMorePublicThanTheOneAroundIt() {
        let map = ScannedPackage.scan(
            target: "struct Order: Equatable { let item: Shop.Item }",
            library: "enum Shop { public struct Item { public init(a: Int) {} } }"
        )
        #expect(map.generator(of: "Order").contains("`item: Shop.Item`"))
    }

    // MARK: - Which type a name means

    /// The one from the module that the file imports, though both are public.
    @Test func aNameMeansTheTypeOfTheImportedModule() {
        let map = ScannedPackage.scan(
            target: ["import Bakery\n" + order],
            modules: ["Bakery": price.replacing("cents", with: "euros"), "Shop": price]
        )
        #expect(map.generator(of: "Order") == madeOrder.replacing("cents", with: "euros"))
        #expect(map.imports() == ["import struct Bakery.Price"])
    }

    @Test func aNameOfAModuleThatTheFileDoesNotImportMeansNothing() {
        let map = ScannedPackage.scan(target: ["import Foundation\n" + order], modules: ["Shop": price])
        #expect(map.generator(of: "Order").contains("`price: Price`"))
        #expect(map.imports().isEmpty)
    }

    @Test func aNameOfTwoImportedModulesIsNotGuessed() {
        let map = ScannedPackage.scan(
            target: ["import Bakery\nimport Shop\n" + order],
            modules: ["Bakery": price, "Shop": price]
        )
        #expect(map.generator(of: "Order").contains("`price: Price`"))
    }

    @Test(arguments: [
        ["@_exported import Shop"],
        ["import Umbrella"],
    ])
    func aModuleThatIsPassedOnCounts(imports: [String]) {
        let map = ScannedPackage.scan(
            target: imports + [imports == ["import Umbrella"] ? "import Umbrella\n" + order : order],
            modules: ["Shop": price, "Umbrella": "@_exported import Shop"]
        )
        #expect(map.generator(of: "Order") == madeOrder)
        #expect(map.imports() == ["import struct Shop.Price"])
    }

    @Test func aNameInADependencyNeverMeansTheTargetsType() {
        let map = ScannedPackage.scan(
            target: "struct Cents: Equatable { let a: Int }\n" + order,
            library: "public struct Price { public init(cents: Cents) {} }\npublic struct Cents { public init() {} }"
        )
        #expect(map.generator(of: "Order").contains("`price: Price`"))
    }

    @Test func aDependencysAliasIsReadInTheDependency() {
        let map = ScannedPackage.scan(
            target: ["import Shop\nstruct Order: Equatable { let price: Amount }"],
            modules: ["Shop": "import Bakery\npublic typealias Amount = Price", "Bakery": price]
        )
        #expect(map.generator(of: "Order") == madeOrder)
        #expect(map.imports() == ["import struct Bakery.Price"])
    }

    @Test func anInternalAliasOfADependencyMeansNothing() {
        let map = ScannedPackage.scan(target: order, library: "typealias Price = Int")
        #expect(map.generator(of: "Order").contains("`price: Price`"))
    }

    /// The two would be one name in the generated file.
    @Test func twoTypesOfOneNameAreNotBothUsed() {
        let map = ScannedPackage.scan(
            target: [
                "import Bakery\nstruct Loaf: Equatable { let price: Price }",
                "import Shop\nstruct Order: Equatable { let price: Price }",
                "import Shop\nstruct Crate: Equatable { let size: Int }",
            ],
            modules: ["Bakery": price, "Shop": price]
        )
        #expect(map.generator(of: "Loaf").contains("`price: Price`"))
        #expect(map.generator(of: "Order").contains("`price: Price`"))
        #expect(map.generator(of: "Crate") == "Gen<Int>.int().map { Crate(size: $0) }")
        #expect(map.imports().isEmpty)
    }

    // MARK: - What is imported

    @Test func onlyAWrittenTestNeedsItsImports() {
        let map = ScannedPackage.scan(target: "struct Order { let price: Price }", library: price)
        #expect(map.imports().isEmpty)
        let tested = ScannedPackage.scan(target: order, library: price)
        #expect(tested.imports() == ["import struct Library.Price"])
        #expect(tested.imports(suppressions: ["equatable_Order"]).isEmpty)
    }

    @Test func aTypeInsideADependencysNeedsThatModule() {
        let map = ScannedPackage.scan(
            target: "extension Shop { struct Line: Equatable { let count: Int } }",
            library: "public enum Shop {}"
        )
        #expect(map.generator(of: "Shop.Line") == "Gen<Int>.int().map { Shop.Line(count: $0) }")
        #expect(map.imports() == ["import enum Library.Shop"])
    }

    @Test func aTypeThatAnotherModuleAddsNeedsBoth() {
        let map = ScannedPackage.scan(
            target: ["import Shop\nimport Bakery\nstruct Order: Equatable { let loaf: Shop.Loaf }"],
            modules: [
                "Shop": "public enum Shop {}",
                "Bakery": "import Shop\nextension Shop { public struct Loaf { public init(a: Int) {} } }",
            ]
        )
        #expect(map.imports() == ["import Bakery", "import enum Shop.Shop"])
    }

    @Test func anActorIsImportedAsAClass() {
        let map = ScannedPackage.scan(
            target: "extension Shop { struct Line: Equatable { let count: Int } }",
            library: "public actor Shop {}"
        )
        #expect(map.imports() == ["import class Library.Shop"])
    }

    @Test func aRecursiveTypesHelperBringsItsImports() {
        let map = ScannedPackage.scan(
            target: "struct Folder: Equatable { let price: Price; let folders: [Folder] }",
            library: price
        )
        #expect(map.imports() == ["import struct Library.Price"])
    }

    @Test func theOrderOfTheFilesDoesNotMatter() {
        let files = ["import Bakery\n" + order, "import Shop\nstruct Loaf: Equatable { let price: Price }"]
        let modules = ["Bakery": price, "Shop": price, "Other": "public struct Price {}"]
        let reasons = (0 ..< 8).map { _ in
            ScannedPackage.scan(target: files, modules: modules).entries.map(\.derivationStrategy)
        }
        #expect(reasons.allSatisfy { $0 == reasons[0] })
    }
}
