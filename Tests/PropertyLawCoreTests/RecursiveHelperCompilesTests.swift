import PropertyBased
@testable import PropertyLawCore
import Testing

private struct Folder: Equatable, Sendable {
    let name: String
    let subfolders: [Self]

    var count: Int { 1 + subfolders.reduce(0) { $0 + $1.count } }
    var depth: Int { 1 + (subfolders.map(\.depth).max() ?? 0) }
}

// swiftlint:disable identifier_name
/// Exactly what the resolver writes for `Folder`. **Don't tidy it up:** `theLiveCopyIsWhatIsWritten` compares it.
private func __genFolder(_ budget: Int) -> Generator<Folder, AnySequence<Any>> {
    if budget <= 0 {
        return zip(Gen<Character>.letterOrNumber.string(of: 0...8), Gen<[Folder]>.always([]))
        .map { Folder(name: $0.0, subfolders: $0.1) }.eraseToAny()
    }
    return zip(Gen<Character>.letterOrNumber.string(of: 0...8), __genFolder(budget - 1).array(of: 0...2))
    .map { Folder(name: $0.0, subfolders: $0.1) }.eraseToAny()
}
// swiftlint:enable identifier_name

/// The function for a type that contains itself, as live code: it compiles, it ends, and its values stay small enough
/// to draw thousands of times (issue #142).
struct RecursiveHelperCompilesTests {

    @Test("the live copy is what the resolver writes")
    func theLiveCopyIsWhatIsWritten() throws {
        let shape = TypeShape(
            name: "Folder",
            kind: .struct,
            inheritedTypes: ["Equatable"],
            hasUserGen: false,
            storedMembers: [
                StoredMember(name: "name", typeName: "String"),
                StoredMember(name: "subfolders", typeName: "[Folder]"),
            ]
        )
        let resolver = GeneratorResolver(types: [shape])
        #expect(resolver.customTypeGenerator(forTypeName: "Folder")?.expression == "__genFolder(4)")
        let helper = try #require(resolver.recursiveHelpers.first)
        #expect(helper.name == "__genFolder")
        #expect(resolver.supportingDeclarations == [helper.declaration])
        #expect(helper.declaration.hasSuffix("""
            func __genFolder(_ budget: Int) -> Generator<Folder, AnySequence<Any>> {
                if budget <= 0 {
                    return zip(Gen<Character>.letterOrNumber.string(of: 0...8), Gen<[Folder]>.always([]))
                    .map { Folder(name: $0.0, subfolders: $0.1) }.eraseToAny()
                }
                return zip(Gen<Character>.letterOrNumber.string(of: 0...8), __genFolder(budget - 1).array(of: 0...2))
                .map { Folder(name: $0.0, subfolders: $0.1) }.eraseToAny()
            }
            """))
    }

    /// Up to 8 on every level made folders of 1,400, and a test of `==` that ran for four minutes.
    @Test("a value reaches the full depth and stays small")
    func valuesAreDeepAndSmall() throws {
        var generator: any SeededRandomNumberGenerator = Xoshiro(
            seed: (0xDEAD_BEEF, 0xCAFE_F00D, 0x1234_5678, 0x9ABC_DEF0)
        )
        let folders = (0 ..< 200).map { _ in __genFolder(4).run(using: &generator) }
        // Two on each of the four levels below the first.
        #expect(folders.allSatisfy { $0.count <= 31 })
        #expect(folders.contains { $0.depth == 5 })
        #expect(folders.contains { $0.subfolders.count == 2 })
    }

    @Test("a list of what a helper makes is short, however deep it holds it, and no other list is", arguments: [
        ("P.array(of: 0...8)", "P.array(of: 0...2)"),
        ("P.set(ofAtMost: 0...8)", "P.set(ofAtMost: 0...2)"),
        ("__genRemark(4).array(of: 0...8)", "__genRemark(4).array(of: 0...2)"),
        ("__boundedGenRemark(4).array(of: 0...8)", "__boundedGenRemark(4).array(of: 0...2)"),
        ("Remark.gen().array(of: 0...8)", "Remark.gen().array(of: 0...8)"),
        ("P.array(of: 0...8).map { $0[...] }", "P.array(of: 0...2).map { $0[...] }"),
        ("P.array(of: 0...8).optional", "P.array(of: 0...2).optional"),
        ("P.array(of: 0...8).array(of: 0...8)", "P.array(of: 0...2).array(of: 0...2)"),
        (
            "zip(Gen<Int>.int(), P.array(of: 0...8)).dictionary(ofAtMost: 0...8)",
            "zip(Gen<Int>.int(), P.array(of: 0...2)).dictionary(ofAtMost: 0...2)"
        ),
        (
            "zip(P.optional, Gen<Int>.int().array(of: 0...8))\n.map { Edge(to: $0.0, tags: $0.1) }.array(of: 0...8)",
            "zip(P.optional, Gen<Int>.int().array(of: 0...8))\n.map { Edge(to: $0.0, tags: $0.1) }.array(of: 0...2)"
        ),
        (
            "Gen.oneOf(\n    P.optional.map { A.one($0) },\n    Gen<Int>.int().set(ofAtMost: 0...8).map { A.b($0) }\n)",
            "Gen.oneOf(\n    P.optional.map { A.one($0) },\n    Gen<Int>.int().set(ofAtMost: 0...8).map { A.b($0) }\n)"
        ),
    ])
    func onlyRecursiveListsAreShort(expression: String, expected: String) {
        let point = "__genNode(budget - 1)"
        let short = RecursiveGeneratorEmitter.shorteningRecursiveLists(in: expression.replacing("P", with: point))
        #expect(short == expected.replacing("P", with: point))
    }
}
