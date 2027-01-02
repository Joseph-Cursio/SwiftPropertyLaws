@testable import PropertyLawDiscoveryTool
import Testing

/// Which of several types of one name is meant, by Swift's rules (issue #149). Every shape here was also put through
/// the compiler.
struct DependencyLookupTests {
    private let order = "struct Order: Equatable { let price: Price }"

    private func price(_ label: String, _ access: String = "public") -> String {
        "\(access) struct Price: Equatable, Sendable { \(access) init(\(label): Int) {} }"
    }

    private func made(_ label: String) -> String {
        "Gen<Int>.int().map { Price(\(label): $0) }.map { Order(price: $0) }"
    }

    // MARK: - Between two dependencies

    /// An import of one name decides, before what is public does.
    @Test func anImportOfOneNameComesFirst() {
        let map = ScannedPackage.scan(
            target: ["import Bakery\nimport Shop\nimport struct Shop.Price\n" + order],
            modules: ["Bakery": price("b"), "Shop": price("s")]
        )
        #expect(map.generator(of: "Order") == made("s"))
        #expect(map.imports() == ["import struct Shop.Price"])
    }

    @Test func aPublicTypeComesBeforeOneThatIsNot() {
        let map = ScannedPackage.scan(
            target: ["import Bakery\nimport Shop\n" + order],
            modules: ["Bakery": price("b", "package"), "Shop": price("s")]
        )
        #expect(map.generator(of: "Order") == made("s"))
    }

    /// Shop passes Core on, and hides its `Price` with one of its own.
    @Test func aModulesOwnTypeHidesTheOneItPassesOn() {
        let map = ScannedPackage.scan(
            target: ["import Shop\n" + order],
            modules: ["Core": price("c"), "Shop": "@_exported import Core\n" + price("s")]
        )
        #expect(map.generator(of: "Order") == made("s"))
    }

    /// `typealias Price = Shop.Price` is the same type, not a second one.
    @Test func anAliasOfTheSameNameIsTheSameType() {
        let map = ScannedPackage.scan(
            target: ["import Shop\nimport Bakery\n" + order],
            modules: ["Shop": price("s"), "Bakery": "import Shop\npublic typealias Price = Shop.Price"]
        )
        #expect(map.generator(of: "Order") == made("s"))
    }

    @Test func aNameWithItsModuleIsThatModules() {
        let map = ScannedPackage.scan(
            target: ["import Bakery\nimport Shop\nstruct Order: Equatable { let price: Shop.Price }"],
            modules: ["Bakery": price("b"), "Shop": price("s")]
        )
        #expect(map.generator(of: "Order") == made("s"))
    }

    @Test func anExtensionOfATypeThatMayBeEitherIsSkipped() throws {
        let map = ScannedPackage.scan(
            target: ["import Bakery\nimport Shop\nextension Price: Identifiable { var id: Int { 1 } }"],
            modules: ["Bakery": price("b"), "Shop": price("s")]
        )
        let skipped = try #require(map.skippedTypes.first)
        #expect(skipped.reason == .ambiguous(["Bakery", "Shop"]))
        #expect(skipped.explanation
            == "declared in each of `Bakery`, `Shop`, and it isn't clear which of them is meant")
    }

    // MARK: - Between the target and a dependency

    @Test func aPrivateTypeOfTheTargetIsNotWhatAnotherFileMeans() {
        let map = ScannedPackage.scan(
            target: ["private struct Price { let p: String }", "import Shop\n" + order],
            modules: ["Shop": price("s")]
        )
        #expect(!map.generator(of: "Order").contains("Price(p:"))
    }

    @Test func theTargetsTypeComesFirst() {
        let map = ScannedPackage.scan(
            target: ["import Shop\nstruct Price: Equatable { let own: Int }\n" + order],
            modules: ["Shop": price("s")]
        )
        #expect(map.generator(of: "Order") == made("own"))
    }

    @Test func aTypeInsideTheSameTypeComesFirst() {
        let map = ScannedPackage.scan(
            target: ["import Shop\nstruct Order: Equatable { let price: Price; struct Price { let own: Int } }"],
            modules: ["Shop": price("s")]
        )
        #expect(map.generator(of: "Order") == "Gen<Int>.int().map { Order.Price(own: $0) }.map { Order(price: $0) }")
    }

    /// Inside the target's own `Price`, `Kind` isn't the `Kind` of Shop's `Price`.
    @Test func nothingInsideANamesakeIsFound() {
        let map = ScannedPackage.scan(
            target: ["import Shop\nenum Kind { case own }\nstruct Price: Equatable { let kind: Kind }"],
            modules: ["Shop": "public struct Price { public enum Kind { case net } }"]
        )
        #expect(map.generator(of: "Price").contains("Kind.own"))
    }

    @Test func aTypeOfTheTargetWithItsModuleIsFound() {
        let map = ScannedPackage.scan(target: [
            "struct Price: Equatable { let n: Int }\nstruct Order: Equatable { let price: Demo.Price }",
        ])
        #expect(map.generator(of: "Order") == "Gen<Int>.int().map { Price(n: $0) }.map { Order(price: $0) }")
    }

    /// The stand-in may not be compiled, so an extension outside `#if` is Shop's type.
    @Test func aStandInInsideIfDoesNotHideTheDependencysType() {
        let map = ScannedPackage.scan(
            target: ["import Shop\n#if os(Linux)\nstruct Size {}\n#endif\n" + order],
            modules: ["Shop": price("s") + "\npublic struct Size: Sendable { public init(s: Int) {} }"]
        )
        #expect(map.generator(of: "Order") == made("s"))
    }

    // MARK: - What is imported

    /// Bakery has to be imported whole for what it adds to `Shop`, and the test compiles without it. With it, `Order`
    /// would be ambiguous.
    @Test func aWholeModuleWithANameOfTheTargetIsLeftOut() {
        let map = ScannedPackage.scan(
            target: ["import Shop\nimport Bakery\nstruct Order: Equatable { let loaf: Shop.Loaf }"],
            modules: [
                "Shop": "public enum Shop {}",
                "Bakery": "import Shop\npublic struct Order {}\n"
                    + "extension Shop { public struct Loaf { public init(a: Int) {} } }",
            ]
        )
        #expect(map.imports() == ["import enum Shop.Shop"])
    }

    /// `for: Shop.Price.self` names the module. `Price` alone is the target's.
    @Test func anExtensionThatNamesItsModuleNeedsAllOfIt() {
        let map = ScannedPackage.scan(
            target: [
                "import Shop\nstruct Price {}\nextension Shop.Price: Identifiable { public var id: Int { 1 } }\n"
                    + "struct Order: Equatable { let price: Shop.Price }",
            ],
            modules: ["Shop": price("s")]
        )
        #expect(map.generator(of: "Shop.Price") == "Gen<Int>.int().map { Shop.Price(s: $0) }")
        #expect(map.generator(of: "Order").contains("`price: Shop.Price`"))
        #expect(map.imports() == ["import Shop"])
    }

    // MARK: - What a test can call

    @Test(arguments: [
        "@available(macOS, unavailable) public init(s: Int) {}",
        "@available(*, unavailable) public init(s: Int) {}",
        "@MainActor public init(s: Int) {}",
    ])
    func anInitializerThatATestCannotCallIsNotCalled(initializer: String) {
        let map = ScannedPackage.scan(
            target: ["import Shop\n" + order],
            modules: ["Shop": "public struct Price: Equatable, Sendable { \(initializer) }"]
        )
        #expect(!map.generator(of: "Order").contains("Price(s:"))
    }

    @Test(arguments: [("", false), ("nonisolated ", true)])
    func aTypeOnTheMainActorIsMadeOnlyByANonisolatedInitializer(modifier: String, isMade: Bool) {
        let map = ScannedPackage.scan(
            target: ["import Shop\n" + order],
            modules: ["Shop": "@MainActor public struct Price: Sendable { \(modifier)public init(s: Int) {} }"]
        )
        #expect((map.generator(of: "Order") == made("s")) == isMade)
    }

    /// Only the system that the tests run on counts.
    @Test func anInitializerMissingOnAnotherSystemIsCalled() {
        let map = ScannedPackage.scan(
            target: ["import Shop\n" + order],
            modules: ["Shop": "public struct Price { @available(tvOS, unavailable) public init(s: Int) {} }"]
        )
        #expect(map.generator(of: "Order") == made("s"))
    }
}
