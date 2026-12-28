import Foundation
import PropertyBased
@testable import PropertyLawCore
import Testing

private struct Folder: Equatable, Sendable {
    let items: [Item]

    var folders: Int {
        items.reduce(1) { count, item in
            if case .folder(let folder) = item { count + folder.folders } else { count }
        }
    }
    var depth: Int {
        items.reduce(1) { depth, item in
            if case .folder(let folder) = item { max(depth, 1 + folder.depth) } else { depth }
        }
    }
}

private enum Item: Equatable, Sendable {
    case file(Int)
    case folder(Folder)
}

// swiftlint:disable identifier_name multiline_function_chains
// Exactly what the resolver writes. **Don't tidy it up:** `theLiveCopyIsWhatIsWritten` reads this file.
private func __genFolder(_ budget: Int) -> Generator<Folder, AnySequence<Any>> {
    if budget <= 0 {
        return Gen<[Item]>.always([]).map { Folder(items: $0) }.eraseToAny()
    }
    return __genItem(budget - 1).array(of: 0...2).map { Folder(items: $0) }.eraseToAny()
}

private func __genItem(_ budget: Int) -> Generator<Item, AnySequence<Any>> {
    if budget <= 0 {
        return Gen.oneOf(
            Gen<Int>.int().map { Item.file($0) }.eraseToAny(),
            __genFolder(budget).map { Item.folder($0) }.eraseToAny()
        ).eraseToAny()
    }
    return Gen.oneOf(
        Gen<Int>.int().map { Item.file($0) }.eraseToAny(),
        __genFolder(budget).map { Item.folder($0) }.eraseToAny()
    ).eraseToAny()
}
// swiftlint:enable identifier_name multiline_function_chains

/// The functions for two types that contain each other, as live code: they compile, they end, and what they make is
/// nested (issue #143).
struct RecursiveGroupCompilesTests {

    @Test("the live copy is what the resolver writes, whichever type is asked for first", arguments: [
        ["Folder", "Item"], ["Item", "Folder"],
    ])
    func theLiveCopyIsWhatIsWritten(asked: [String]) throws {
        let resolver = GeneratorResolver(types: [
            TypeShape(
                name: "Folder",
                kind: .struct,
                inheritedTypes: ["Equatable"],
                hasUserGen: false,
                storedMembers: [StoredMember(name: "items", typeName: "[Item]")]
            ),
            TypeShape(
                name: "Item",
                kind: .enum,
                inheritedTypes: ["Equatable"],
                hasUserGen: false,
                enumCases: [("file", "Int"), ("folder", "Folder")].map { name, typeName in
                    EnumCase(name: name, associatedValues: [InitializerParameter(label: nil, typeName: typeName)])
                }
            ),
        ])
        for name in asked {
            #expect(resolver.customTypeGenerator(forTypeName: name)?.expression == "__gen\(name)(4)")
        }
        let live = try String(contentsOfFile: #filePath, encoding: .utf8)
        #expect(resolver.recursiveHelpers.count == 2)
        for helper in resolver.recursiveHelpers {
            let start = try #require(helper.declaration.firstRange(of: "func ")).lowerBound
            #expect(live.contains("private \(helper.declaration[start...])\n"))
        }
    }

    /// The item in between costs a folder none of its levels.
    @Test("a folder reaches the full depth through its items, and stays small")
    func valuesAreDeepAndSmall() {
        var generator: any SeededRandomNumberGenerator = Xoshiro(
            seed: (0xDEAD_BEEF, 0xCAFE_F00D, 0x1234_5678, 0x9ABC_DEF0)
        )
        let folders = (0 ..< 2_000).map { _ in __genFolder(4).run(using: &generator) }
        #expect(folders.allSatisfy { $0.folders <= 31 })
        #expect(folders.contains { $0.depth == 5 })
        #expect(folders.allSatisfy { $0.depth <= 5 })
    }
}
