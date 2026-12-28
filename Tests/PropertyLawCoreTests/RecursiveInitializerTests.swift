@testable import PropertyLawCore
import Testing

/// Types that lead back to each other and have several initializers. The strategist takes the first one whose
/// parameters can all be made, which may lead around in a circle where a later one ends.
struct RecursiveInitializerTests {

    private func shape(_ name: String, _ members: [(String, String)]) -> TypeShape {
        TypeShape(
            name: name,
            kind: .struct,
            inheritedTypes: ["Equatable"],
            hasUserGen: false,
            storedMembers: members.map { StoredMember(name: $0.0, typeName: $0.1) }
        )
    }

    /// A type with an initializer for each list of parameter types.
    private func initShape(_ name: String, _ initializers: [[String]]) -> TypeShape {
        TypeShape(
            name: name,
            kind: .struct,
            inheritedTypes: ["Equatable"],
            hasUserGen: false,
            hasUserInit: true,
            initializers: initializers.map { typeNames in
                InitializerSignature(
                    parameters: typeNames.map { InitializerParameter(label: nil, typeName: $0) },
                    isFailable: false,
                    isThrowing: false
                )
            }
        )
    }

    /// `Other` can be made without `Endless`, through its second initializer. It no longer leads back to anything then.
    @Test("a type is made in another way once a part of its group is ruled out")
    func anotherInitializerIsTried() {
        for asked in [["Other", "Endless"], ["Endless", "Other"]] {
            let resolver = GeneratorResolver(types: [
                shape("Endless", [("same", "Endless"), ("others", "[Other]")]),
                initShape("Other", [["[Endless]"], ["Int"]]),
            ])
            // The first answer already counts, so nothing is asked twice.
            for name in asked {
                #expect(resolver.customTypeGenerator(forTypeName: name)?.expression
                    == (name == "Other" ? "Gen<Int>.int().map { Other($0) }" : nil))
            }
            #expect(resolver.supportingDeclarations.isEmpty)
        }
    }

    /// `Document` has a value without `JSON`, whose every value holds another one. Only `JSON` can't be made.
    @Test("a type leaves out the initializer that never ends, and keeps the rest", arguments: [
        ["Archive", "Document", "JSON"], ["JSON", "Document", "Archive"]
    ])
    func aCircleIsBrokenWhereItCanBe(asked: [String]) {
        let resolver = GeneratorResolver(types: [
            shape("Archive", [("document", "Document")]),
            initShape("Document", [["JSON"], ["Int"]]),
            shape("JSON", [("array", "Array_"), ("document", "Document")]),
            shape("Array_", [("first", "JSON")]),
        ])
        let made = Dictionary(uniqueKeysWithValues: asked.map {
            ($0, resolver.customTypeGenerator(forTypeName: $0)?.expression)
        })
        #expect(made["Archive"] == "Gen<Int>.int().map { Document($0) }.map { Archive(document: $0) }")
        #expect(made["Document"] == "Gen<Int>.int().map { Document($0) }")
        #expect(made["JSON"] == .some(nil))
        #expect(resolver.resolutionFailure(forTypeName: "JSON") == .unterminatedRecursion)
        #expect(resolver.supportingDeclarations.isEmpty)
    }

    /// Each can be made without the other here, or of the other once that one is made without it.
    @Test("a circle where one type has another way out leaves nobody without a generator")
    func theOthersAreMadeOfTheOneThatCan() {
        for asked in [["A", "B"], ["B", "A"]] {
            let resolver = GeneratorResolver(types: [initShape("A", [["B"], ["Int"]]), shape("B", [("a", "A")])])
            for name in asked { _ = resolver.customTypeGenerator(forTypeName: name) }
            #expect(resolver.customTypeGenerator(forTypeName: "A")?.expression == "Gen<Int>.int().map { A($0) }")
            #expect(resolver.customTypeGenerator(forTypeName: "B")?.expression
                == "Gen<Int>.int().map { A($0) }.map { B(a: $0) }")
            #expect(resolver.supportingDeclarations.isEmpty)
        }
    }

    /// `A` leaves its first initializer only if the next one leads out of the circle, and here that one copies. `B`
    /// still needs itself, in a list, so it isn't sure to have a way out and doesn't go first.
    @Test("the way out of a circle has to lead out of it")
    func aWayOutLeadsOut() {
        for asked in [["A", "B"], ["B", "A"]] {
            let resolver = GeneratorResolver(types: [
                initShape("A", [["B"], ["A"]]),
                initShape("B", [["A"], ["[B]"]]),
            ])
            for name in asked { _ = resolver.customTypeGenerator(forTypeName: name) }
            #expect(resolver.customTypeGenerator(forTypeName: "A")?.expression == "__genB(4).map { A($0) }")
        }
    }

    /// While `Usage` was under way, `Token` left the initializer that takes a `Source` for the one that takes a
    /// `Usage`. `Usage` can't be made, because nothing is known about `Widget`.
    @Test("an initializer is taken up again when the one that replaced it needs a type that fails", arguments: [
        ["Usage", "Token", "Source", "Report"], ["Report", "Source", "Token", "Usage"]
    ])
    func aSkippedInitializerIsTakenUpAgain(asked: [String]) {
        let resolver = GeneratorResolver(types: [
            shape("Usage", [("token", "Token"), ("widget", "Widget")]),
            initShape("Token", [["Source"], ["Usage"]]),
            initShape("Source", [["Token"], ["[Source]"]]),
            shape("Report", [("token", "Token")]),
        ])
        for name in asked { _ = resolver.customTypeGenerator(forTypeName: name) }
        #expect(resolver.customTypeGenerator(forTypeName: "Usage") == nil)
        #expect(resolver.customTypeGenerator(forTypeName: "Report")?.expression
            == "__genSource(4).map { Token($0) }.map { Report(token: $0) }")
    }

    /// `Scope` can do without all the others, and `Module` can then be made of it. `Module` used to leave that
    /// initializer at the same time, for one that needs an `Expr`, which can't be made.
    @Test("the type that is sure to have a way out of a circle goes first", arguments: [
        ["Expr", "Module", "Scope"], ["Module", "Scope", "Expr"], ["Scope", "Expr", "Module"]
    ])
    func aSureWayOutGoesFirst(asked: [String]) {
        let resolver = GeneratorResolver(types: [
            shape("Expr", [("scope", "Scope"), ("inner", "Expr")]),
            initShape("Scope", [["[Expr]", "Module"], ["Int"]]),
            initShape("Module", [["Scope"], ["[Expr]"]]),
        ])
        for name in asked { _ = resolver.customTypeGenerator(forTypeName: name) }
        #expect(resolver.customTypeGenerator(forTypeName: "Expr") == nil)
        #expect(resolver.customTypeGenerator(forTypeName: "Module")?.expression
            == "Gen<Int>.int().map { Scope($0) }.map { Module($0) }")
    }

    @Test("an initializer that copies is passed over for one that takes a list")
    func aCopyingInitializerIsPassedOver() throws {
        let resolver = GeneratorResolver(types: [initShape("Folder", [["Folder"], ["Folder", "Int"], ["[Folder]"]])])
        #expect(resolver.customTypeGenerator(forTypeName: "Folder")?.expression == "__genFolder(4)")
        #expect(try #require(resolver.supportingDeclarations.first)
            .contains("return __genFolder(budget - 1).array(of: 0...2).map { Folder($0) }"))
    }

    /// The first initializer asks for `Node` and is then turned down, so `Leaf` doesn't lead back to it.
    @Test("a type that was asked for and not used makes no cycle")
    func whatIsNotUsedDoesNotCount() {
        let resolver = GeneratorResolver(types: [
            shape("Node", [("leaf", "Leaf")]),
            initShape("Leaf", [["Node", "Widget"], ["Int"]]),
        ])
        #expect(resolver.customTypeGenerator(forTypeName: "Node")?.expression
            == "Gen<Int>.int().map { Leaf($0) }.map { Node(leaf: $0) }")
        #expect(resolver.supportingDeclarations.isEmpty)
    }

    /// `Design` was worked out for an initializer that `Cover` then turned down, while `Album` was still open. It kept
    /// a call to `__genAlbum`, which nothing declares: `Album` doesn't lead back to itself.
    @Test("a type that only a turned-down initializer asked for is worked out again", arguments: [
        ["Album", "Cover", "Design"], ["Design", "Cover", "Album"], ["Cover", "Design", "Album"]
    ])
    func whatATurnedDownInitializerAskedForIsForgotten(asked: [String]) {
        let resolver = GeneratorResolver(types: [
            shape("Album", [("cover", "Cover")]),
            initShape("Cover", [["Design", "Widget"], ["Int"]]),
            shape("Design", [("albums", "[Album]")]),
        ])
        for name in asked { _ = resolver.customTypeGenerator(forTypeName: name) }
        #expect(resolver.customTypeGenerator(forTypeName: "Design")?.expression == """
            Gen<Int>.int().map { Cover($0) }.map { Album(cover: $0) }.array(of: 0...8).map { Design(albums: $0) }
            """)
        #expect(resolver.supportingDeclarations.isEmpty)
    }
}
