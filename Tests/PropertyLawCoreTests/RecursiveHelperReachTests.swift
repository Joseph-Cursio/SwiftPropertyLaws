@testable import PropertyLawCore
import Testing

/// Ways a type can contain itself that used to give a call to a function nobody declares, or a function that isn't
/// Swift (issue #142).
struct RecursiveHelperReachTests {

    private func shape(_ name: String, _ members: [(String, String)]) -> TypeShape {
        TypeShape(
            name: name,
            kind: .struct,
            inheritedTypes: ["Equatable"],
            hasUserGen: false,
            storedMembers: members.map { StoredMember(name: $0.0, typeName: $0.1) }
        )
    }

    /// An alias was taken for the type that repeats, and got a call to `__genKids`. What it gave inside `Node` was also
    /// kept for `Album`, where there is no `budget`.
    @Test("an alias leads to the function of the type itself, whichever is asked for first", arguments: [
        ["[Node]", "Kids", "__genNode(4).array(of: 0...8).map { Album(all: $0) }"],
        ["Node", "[Kids]", "__genNode(4).array(of: 0...8).map { Album(all: $0) }"],
        ["Node", "Kids?", "__genNode(4).optional.map { Album(all: $0) }"],
    ], [["Node", "Album"], ["Album", "Node"], ["Kids", "Album", "Node"]])
    func anAliasIsNotWhereATypeRepeats(spellings: [String], asked: [String]) {
        let (underlying, member) = (spellings[0], spellings[1])
        let resolver = GeneratorResolver(
            types: [
                shape("Node", [("id", "Int"), ("kids", member)]),
                shape("Album", [("all", member)]),
            ],
            aliases: ["Kids": underlying]
        )
        for name in asked { _ = resolver.customTypeGenerator(forTypeName: name) }
        #expect(resolver.customTypeGenerator(forTypeName: "Node")?.expression == "__genNode(4)")
        #expect(resolver.customTypeGenerator(forTypeName: "Album")?.expression == spellings[2])
        #expect(resolver.recursiveHelpers.map(\.name) == ["__genNode"])
        #expect(resolver.supportingDeclarations.first?.contains("__genNode(budget - 1)") == true)
    }

    @Test("aliases that only name each other resolve to nothing")
    func aliasesInACircle() {
        let resolver = GeneratorResolver(types: [], aliases: ["Left": "[Right]", "Right": "Left?"])
        #expect(resolver.customTypeGenerator(forTypeName: "Left") == nil)
        #expect(resolver.resolutionFailure(forTypeName: "Left") == .aliasUnresolved(underlying: "[Right]"))
    }

    @Test("an escaped name loses its backticks in the function's name, and nowhere else")
    func escapedNames() throws {
        let resolver = GeneratorResolver(types: [shape("Key.`default`", [("others", "[`default`]")])])
        #expect(resolver.customTypeGenerator(forTypeName: "Key.`default`")?.expression == "__genKeydefault(4)")
        let declaration = try #require(resolver.supportingDeclarations.first)
        #expect(declaration.contains("func __genKeydefault(_ budget: Int) -> Generator<Key.`default`, "))
        #expect(declaration.contains("__genKeydefault(budget - 1).array(of: 0...2)"))
    }

    /// Up to 8 comments on every level of a topic, each with its replies, made topics of 440 parts instead of 140.
    @Test("a list of another type that contains itself is short on every level, the last one included")
    func listsOfAnotherSuchTypeAreShort() throws {
        let resolver = GeneratorResolver(types: [
            shape("Remark", [("replies", "[Remark]")]),
            shape("Topic", [("comments", "[Remark]"), ("subtopics", "[Topic]")]),
        ])
        _ = resolver.customTypeGenerator(forTypeName: "Topic")
        let topic = try #require(resolver.recursiveHelpers.first { $0.name == "__genTopic" }).declaration
        #expect(topic.contains("zip(__genRemark(4).array(of: 0...2), Gen<[Topic]>.always([]))"))
        #expect(topic.contains("zip(__genRemark(4).array(of: 0...2), __genTopic(budget - 1).array(of: 0...2))"))
    }
}
