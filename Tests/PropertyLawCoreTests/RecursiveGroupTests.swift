@testable import PropertyLawCore
import Testing

/// Types that lead back to each other, such as people who have teams, which have people (issue #143). The one asked for
/// second got `__genTeam(budget - 1)` in its test, where there is no `budget`.
struct RecursiveGroupTests {

    private func shape(
        _ name: String,
        _ members: [(String, String)],
        conformingTo inheritedTypes: [String] = ["Equatable"]
    ) -> TypeShape {
        TypeShape(
            name: name,
            kind: .struct,
            inheritedTypes: inheritedTypes,
            hasUserGen: false,
            storedMembers: members.map { StoredMember(name: $0.0, typeName: $0.1) }
        )
    }

    /// The text of the function that makes `name`.
    private func declaration(of name: String, in resolver: GeneratorResolver) throws -> String {
        try #require(resolver.recursiveHelpers.first { $0.name == name }).declaration
    }

    @Test("both of a pair get a function, whichever is asked for first", arguments: [
        ["Person", "Team"], ["Team", "Person"]
    ])
    func aPairGetsTwoFunctions(asked: [String]) throws {
        let resolver = GeneratorResolver(types: [
            shape("Person", [("teams", "[Team]")]),
            shape("Team", [("members", "[Person]")]),
        ])
        for name in asked {
            #expect(resolver.customTypeGenerator(forTypeName: name)?.expression == "__gen\(name)(4)")
        }
        #expect(resolver.recursiveHelpers.map(\.name) == ["__genPerson", "__genTeam"])
        #expect(asked.allSatisfy(resolver.isRecursive))
        let person = try declaration(of: "__genPerson", in: resolver)
        #expect(person.contains("return Gen<[Team]>.always([]).map { Person(teams: $0) }"))
        #expect(person.contains("return __genTeam(budget - 1).array(of: 0...2).map { Person(teams: $0) }"))
    }

    /// `B` had a function that called `__genA`, and nothing declared that one.
    @Test("a type that holds itself and another one that leads back to it")
    func aCycleInsideACycle() throws {
        let resolver = GeneratorResolver(types: [
            shape("A", [("bs", "[B]")]),
            shape("B", [("bs", "[B]"), ("as", "Set<A>")]),
        ])
        _ = resolver.customTypeGenerator(forTypeName: "A")
        #expect(resolver.recursiveHelpers.map(\.name) == ["__genA", "__genB"])
        let second = try declaration(of: "__genB", in: resolver)
        #expect(second.contains("zip(Gen<[B]>.always([]), Gen<Set<A>>.always([]))"))
        #expect(second.contains("zip(__genB(budget - 1).array(of: 0...2), __genA(budget - 1).set(ofAtMost: 0...2))"))
    }

    /// An entry holds a folder with no list in between. The folder, asked for first, used to get no generator.
    @Test("a call without a wrapper passes on the whole budget, in both arms", arguments: [
        ["Folder", "Entry"], ["Entry", "Folder"]
    ])
    func aBareCallSpendsNothing(asked: [String]) throws {
        let resolver = GeneratorResolver(types: [
            shape("Folder", [("entries", "[Entry]")]),
            shape("Entry", [("folder", "Folder"), ("next", "Folder?")]),
        ])
        for name in asked { #expect(resolver.customTypeGenerator(forTypeName: name) != nil) }
        let entry = try declaration(of: "__genEntry", in: resolver)
        #expect(entry.contains("zip(__genFolder(budget), Gen<Folder?>.always(nil))"))
        #expect(entry.contains("zip(__genFolder(budget), __genFolder(budget - 1).optional)"))
    }

    @Test("types that must hold each other can't be made, and what holds them says so")
    func anEndlessPairIsRefused() {
        for asked in [["L", "R", "Holder"], ["Holder", "R", "L"]] {
            let resolver = GeneratorResolver(types: [
                shape("L", [("r", "R"), ("holders", "[Holder]")]),
                shape("R", [("l", "L")]),
                shape("Holder", [("l", "L")]),
            ])
            for name in asked { #expect(resolver.customTypeGenerator(forTypeName: name) == nil) }
            #expect(resolver.supportingDeclarations.isEmpty)
            #expect(resolver.resolutionFailure(forTypeName: "R") == .unterminatedRecursion)
            guard case .noStrategy(let reason) = resolver.resolutionFailure(forTypeName: "Holder") else {
                Issue.record("Holder needs a reason of its own")
                continue
            }
            #expect(reason.contains("stored property `l: L` resolves to no generator"))
        }
    }

    /// `X` was worked out while `T` still looked as if it could be made.
    @Test("a type that can't be made takes with it only what needs it", arguments: [["T", "X", "Y"], ["Y", "X", "T"]])
    func aFailureReachesWhatWasWorkedOutBefore(asked: [String]) {
        let resolver = GeneratorResolver(types: [
            shape("T", [("xs", "[X]"), ("ys", "[Y]"), ("view", "Widget")]),
            shape("X", [("ts", "[T]")]),
            shape("Y", [("others", "[Y]")]),
        ])
        for name in asked { _ = resolver.customTypeGenerator(forTypeName: name) }
        #expect(resolver.customTypeGenerator(forTypeName: "T") == nil)
        #expect(resolver.customTypeGenerator(forTypeName: "X") == nil)
        #expect(resolver.customTypeGenerator(forTypeName: "Y")?.expression == "__genY(4)")
        #expect(resolver.recursiveHelpers.map(\.name) == ["__genY"])
    }

    @Test("a function is found by its whole name", arguments: ["🌳", "Col·lecció", "日本", "A_1"])
    func anyNameThatSwiftTakes(name: String) {
        let resolver = GeneratorResolver(types: [shape(name, [("kids", "[\(name)]")])])
        #expect(resolver.customTypeGenerator(forTypeName: name)?.expression == "__gen\(name)(4)")
        #expect(resolver.recursiveHelpers.map(\.name) == ["__gen\(name)"])
    }

    /// The file that calls `__genTeam` needs Foundation, though only `Person` names something from it.
    @Test("every type of a group needs the modules that any of them needs", arguments: [
        ["Club", "Team", "Person"], ["Person", "Team", "Club"]
    ])
    func importsAreShared(asked: [String]) {
        let resolver = GeneratorResolver(types: [
            shape("Person", [("born", "Date"), ("teams", "[Team]")]),
            shape("Team", [("members", "[Person]")]),
            shape("Club", [("first", "Team")]),
        ])
        #expect(asked.allSatisfy {
            resolver.customTypeGenerator(forTypeName: $0)?.requiredImports == ["Foundation"]
        })
    }

    /// `Total` adds, so the items and parts inside it are bounded. Asked for by itself, `Part` isn't.
    @Test("a group is made with small integers inside a type that adds, and in full elsewhere")
    func bothIntegerRanges() {
        let resolver = GeneratorResolver(
            types: [
                shape("Total", [("item", "Item")], conformingTo: ["AdditiveArithmetic"]),
                shape("Item", [("price", "Int"), ("parts", "[Part]")]),
                shape("Part", [("item", "Item?")]),
            ],
            integers: .boundedInTypesThatAdd
        )
        #expect(resolver.customTypeGenerator(forTypeName: "Part")?.expression == "__genPart(4)")
        #expect(resolver.customTypeGenerator(forTypeName: "Total")?.expression
            == "__boundedGenItem(4).map { Total(item: $0) }")
        #expect(resolver.recursiveHelpers.map(\.name)
            == ["__genItem", "__boundedGenItem", "__genPart", "__boundedGenPart"])
        #expect(resolver.supportingDeclarations.allSatisfy {
            $0.contains("func __bounded") != $0.contains("__genItem(budget") || $0.contains("func __genItem")
        })
    }

    @Test("a type that adds ends at its last level, and can be endless, like any other")
    func aTypeThatAddsEndsToo() throws {
        let resolver = GeneratorResolver(
            types: [
                shape("Sum", [("parts", "[Sum]"), ("n", "Int")], conformingTo: ["AdditiveArithmetic"]),
                shape("Bad", [("same", "Bad")], conformingTo: ["AdditiveArithmetic"]),
            ],
            integers: .boundedInTypesThatAdd
        )
        #expect(resolver.customTypeGenerator(forTypeName: "Sum")?.expression == "__boundedGenSum(4)")
        #expect(try declaration(of: "__boundedGenSum", in: resolver).contains("return zip(Gen<[Sum]>.always([]), "))
        #expect(resolver.customTypeGenerator(forTypeName: "Bad") == nil)
        #expect(resolver.resolutionFailure(forTypeName: "Bad") == .unterminatedRecursion)
    }
}
