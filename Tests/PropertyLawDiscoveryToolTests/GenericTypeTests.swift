import PropertyLawCore
@testable import PropertyLawDiscoveryTool
import Testing

/// A check can't name a generic type without saying what its parameters are
/// (issue #123).
struct GenericTypeTests {

    /// Each way to be generic, and to be inside a generic type.
    @Test(arguments: [
        ("struct Tagged<Item>: Equatable {}", "Tagged", "Tagged"),
        ("final class Tagged<Item>: Equatable, Sendable {}", "Tagged", "Tagged"),
        ("struct Tagged<each Item>: Equatable {}", "Tagged", "Tagged"),
        ("struct Tagged<let size: Int>: Equatable {}", "Tagged", "Tagged"),
        ("struct Tagged<Item> {}\nextension Tagged: Equatable {}", "Tagged", "Tagged"),
        ("struct `Tagged`<Item>: Equatable {}", "`Tagged`", "Tagged"),
        ("struct Basket<Item> { enum Label: Equatable { case gift } }", "Basket.Label", "Basket"),
        ("struct Basket<Item> { enum Kind { struct Label: Equatable {} } }", "Basket.Kind.Label", "Basket"),
        ("struct Basket<Item> {}\nextension Basket { struct Label: Equatable {} }", "Basket.Label", "Basket"),
        ("struct Basket<Item> {}\nextension Basket where Item: Hashable { struct Label: Equatable {} }",
         "Basket.Label", "Basket"),
        ("struct Pair<One, Two> {}\nextension Pair where One == Int { struct Label: Equatable {} }",
         "Pair.Label", "Pair"),
        ("struct Pair<One, Two> {}\nextension Pair where One == Two { struct Label: Equatable {} }",
         "Pair.Label", "Pair"),
        ("struct Pair<One, Two> {}\nextension Pair where One == [Two] { struct Label: Equatable {} }",
         "Pair.Label", "Pair"),
        ("extension Dictionary { struct Label: Equatable {} }", "Dictionary.Label", "Dictionary"),
        ("extension Dictionary where Key == String { struct Label: Equatable {} }", "Dictionary.Label", "Dictionary"),
        ("extension Swift.Array { struct Label: Equatable {} }", "Swift.Array.Label", "Array"),
        ("extension Array: Semigroup {}", "Array", "Array"),
    ])
    func oneWithAnOpenParameterIsSkipped(source: String, name: String, open: String) throws {
        let map = try scan(source)
        #expect(map.entries.map(\.typeName).contains(name) == false)
        #expect(map.skippedTypes.first { $0.typeName == name }?.reason == .generic(open))
    }

    /// Here the type can be named, or the scan can't be sure that it can't.
    @Test(arguments: [
        ("struct Basket<Item> {}\nextension Basket where Item == Int { struct Label: Equatable {} }", "Basket.Label"),
        ("struct Basket<Item> {}\nextension Basket where Int == Item { struct Label: Equatable {} }", "Basket.Label"),
        ("struct Pair<A, B> {}\nextension Pair where A == [B], B == Int { struct Label: Equatable {} }", "Pair.Label"),
        ("extension Array where Element == Int { struct Label: Equatable {} }", "Array.Label"),
        ("struct Basket<Item> {}\nextension Basket<Int>: Equatable {}", "Basket<Int>"),
        ("extension Foundation.Array { struct Label: Equatable {} }\nstruct Foundation { struct Array {} }",
         "Foundation.Array.Label"),
        ("struct Array { struct Label: Equatable {} }", "Array.Label"),
        ("enum Theme { struct Button<Item> {} }\nstruct Button: Equatable {}", "Button"),
        ("#if DEBUG\nstruct Button<Item> {}\n#endif\nstruct Button: Equatable {}", "Button"),
        ("extension Unknown { struct Label: Equatable {} }", "Unknown.Label"),
    ])
    func oneThatCanBeNamedIsKept(source: String, name: String) throws {
        #expect(try checks(of: name, in: scan(source)) == [.equatable])
    }

    /// Without a check there is nothing to skip.
    @Test func oneThatDeclaresNothingToCheckIsNotSkipped() throws {
        let map = try scan("struct Basket<Item> { struct Label {} }")
        #expect(map.skippedTypes.isEmpty)
        #expect(map.entries.map(\.typeName) == ["Basket", "Basket.Label"])
    }

    @Test func aDependencysTypeMayBeTheGenericOne() throws {
        let context = "public struct Deque<Element>: Sendable {}\nstruct Rope<Element> {}\npublic struct Row {}"
        let source = "import Core\nextension Deque { struct Mark: Equatable {} }\nextension Core.Deque: Semigroup {}"
        #expect(try scan(source, context: context).skippedTypes.map(\.reason)
            == [.generic("Deque"), .generic("Deque")])
        // The target's own comes first, and one that isn't public can't be meant.
        let own = "struct Deque { struct Mark: Equatable {} }\nextension Rope { struct Mark: Equatable {} }"
        let map = try scan(own, context: context)
        #expect(map.entries.map(\.typeName).contains("Deque.Mark"))
        #expect(map.skippedTypes.contains { $0.reason == .generic("Rope") } == false)
    }

    /// Swift takes the parameter from the generator, and only from there.
    @Test(arguments: [
        "extension Box where Item == Int { static func gen() -> Generator<Box, Shrink> {} }",
        "extension Box<Int> { static func gen() -> Generator<Box, Shrink> {} }",
        "extension Box { static func gen() -> Generator<Box, Shrink> where Item == Int {} }",
        "extension Demo.Box where Item == Int { static func gen() -> Generator<Box, Shrink> {} }",
    ])
    func aGeneratorThatFixesTheParameterKeepsTheCheck(generator: String) throws {
        let fixture = try Fixture(files: ["Box.swift": "struct Box<Item>: Equatable { let size: Int }\n" + generator])
        defer { fixture.remove() }
        let map = ModuleScanner.scan(sourceFiles: fixture.sourcePaths, module: "Demo")
        let entry = try #require(map.entries.first { $0.typeName == "Box" })
        #expect(entry.derivationStrategy == .userGen)
    }

    @Test(arguments: [
        "extension Box { static func gen() -> Generator<Box, Shrink> {} }",
        "extension Box where Item: Hashable { static func gen() -> Generator<Box, Shrink> {} }",
        "extension Box where Item == Int { func gen() {} }",
        "extension Box where Item == Int { static func generate() {} }",
    ])
    func aGeneratorThatLeavesTheParameterOpenDoesNot(generator: String) throws {
        let map = try scan("struct Box<Item>: Equatable { let size: Int }\n" + generator)
        #expect(map.skippedTypes.map(\.reason) == [.generic("Box")])
    }

    /// Declaring the conformance that the other reasons ask for wouldn't help.
    @Test func itIsTheReasonGivenBeforeTheOthers() throws {
        let map = try scan("public struct Tagged<Item>: Codable {}\nfinal class Box<Item>: Codable {}")
        #expect(map.skippedTypes.map(\.reason) == [.generic("Box"), .generic("Tagged")])
    }

    @Test func theReasonSaysWhatToDo() {
        #expect(SkippedType(typeName: "Tagged", reason: .generic("Tagged")).explanation == """
        generic — a check has to name a concrete type, so write it by hand, with `Tagged<…>` filled in
        """)
        #expect(SkippedType(typeName: "Basket.Label", reason: .generic("Basket")).explanation == """
        inside the generic type `Basket` — a check has to name a concrete type, so write it by hand, \
        with `Basket<…>` filled in
        """)
    }
}
