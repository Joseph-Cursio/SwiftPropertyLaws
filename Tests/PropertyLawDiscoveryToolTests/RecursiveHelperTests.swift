import Foundation
@testable import PropertyLawDiscoveryTool
import Testing

/// A type that holds a list of itself is made by a function, and the file that calls the function has to declare it
/// (issue #142). `RecursiveHelperCompilesTests` runs the same text.
struct RecursiveHelperTests {

    private func scan(_ source: String) throws -> ConformanceMap {
        let directory = NSTemporaryDirectory().appending("PropertyLawHelper-\(UUID().uuidString)/")
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: directory) }
        try source.write(toFile: directory + "Sample.swift", atomically: true, encoding: .utf8)
        return ModuleScanner.scan(sourceFiles: [directory + "Sample.swift"])
    }

    private func generated(from source: String, suppressions: Set<String> = []) throws -> String {
        GeneratedFileEmitter.emit(target: "Demo", map: try scan(source), suppressions: suppressions)
    }

    /// The functions declared at the top level, in order.
    private func declared(in file: String) -> [String] {
        file.split(separator: "\n").filter { $0.contains("func __") }.map(String.init)
    }

    @Test("the file declares the function between its imports and its suites")
    func theHelperIsWrittenAboveTheSuites() throws {
        let file = try generated(from: "struct Folder: Equatable { let name: String; let subfolders: [Folder] }")
        #expect(file.contains("""
            @testable import Demo

            /// Depth-budgeted generator for the recursive type `Folder`.
            /// The budget bounds tree depth; at zero the self-referential slots
            /// yield their empty form so construction terminates.
            private func __genFolder(_ budget: Int) -> Generator<Folder, AnySequence<Any>> {
                if budget <= 0 {
                    return zip(Gen<Character>.letterOrNumber.string(of: 0...8), Gen<[Folder]>.always([]))
                    .map { Folder(name: $0.0, subfolders: $0.1) }.eraseToAny()
                }
                return zip(Gen<Character>.letterOrNumber.string(of: 0...8), __genFolder(budget - 1).array(of: 0...2))
                .map { Folder(name: $0.0, subfolders: $0.1) }.eraseToAny()
            }

            // Folder —
            """))
        #expect(file.contains("__genFolder(4).array(of: 0...8)"))
    }

    @Test("a function that only another one calls is declared too, each once and by name")
    func helpersOfHelpersAreWritten() throws {
        let file = try generated(from: """
            struct Label { let synonyms: [Label] }
            struct Folder { let label: Label; let subfolders: [Folder] }
            struct Shelf: Equatable { let top: Folder }
            struct Cabinet: Equatable { let top: Folder }
            """)
        #expect(declared(in: file) == [
            "private func __genFolder(_ budget: Int) -> Generator<Folder, AnySequence<Any>> {",
            "private func __genLabel(_ budget: Int) -> Generator<Label, AnySequence<Any>> {",
        ])
    }

    /// The type asked for second got the call that belongs inside the other's function (issue #143). A scan asks in the
    /// order of the names, so the pair is here under both.
    @Test("two types that contain each other get a function each, and their tests start from a number", arguments: [
        ("Person", "Team"), ("Zebra", "Herd"),
    ])
    func aPairIsWritten(first: String, second: String) throws {
        let file = try generated(from: """
            struct \(first): Equatable { let name: String; let others: [\(second)] }
            struct \(second): Equatable { let members: [\(first)] }
            """)
        #expect(declared(in: file) == [first, second].sorted().map {
            "private func __gen\($0)(_ budget: Int) -> Generator<\($0), AnySequence<Any>> {"
        })
        let suites = try #require(file.firstRange(of: "@Suite")).lowerBound
        #expect(!file[suites...].contains("budget"))
        #expect(file[suites...].contains("using: __gen\(first)(4).array(of: 0...8).map { \(second)(members: $0) }"))
    }

    @Test("a scaffold for one that contains such a type declares both functions")
    func scaffoldsCarryAPair() throws {
        let map = try scan("""
            struct Person: Equatable { let teams: [Team] }
            struct Team: Equatable { let members: [Person] }
            struct Doc: Equatable { let owner: Person; let view: Widget }
            """)
        let scaffold = try #require(ScaffoldFileEmitter.emit(map: map))
        #expect(scaffold.contains("zip(__genPerson(4), <#Generator<Widget>#>)"))
        #expect(declared(in: scaffold).count == 2)
    }

    @Test("a type that adds and one that doesn't get a function each")
    func bothIntegerRangesAreWritten() throws {
        let file = try generated(from: """
            struct Node: Equatable { let size: Int; let children: [Node] }
            struct Total: Semigroup, Equatable { let root: Node }
            """)
        #expect(declared(in: file) == [
            "private func __genNode(_ budget: Int) -> Generator<Node, AnySequence<Any>> {",
            "private func __boundedGenNode(_ budget: Int) -> Generator<Node, AnySequence<Any>> {",
        ])
    }

    /// Suppressing the test is how a user gets past a type whose generated code doesn't compile.
    @Test("a function that no test calls is left out", arguments: [
        ("struct Folder: Equatable { let subfolders: [Folder] }", ["equatable_Folder"]),
        ("struct Folder { let subfolders: [Folder] }", []),
        ("struct Folder { let subfolders: [Folder] }; struct Doc: Equatable { let top: Folder; let view: Widget }", []),
    ] as [(String, Set<String>)])
    func helpersNothingCallsAreLeftOut(source: String, suppressions: Set<String>) throws {
        #expect(try !scan(source).recursiveHelpers.isEmpty)
        #expect(declared(in: try generated(from: source, suppressions: suppressions)).isEmpty)
    }

    /// `private` in both files, because the scaffold is moved into the same test target.
    @Test("a scaffold declares the functions its stubs call")
    func scaffoldsCarryTheirHelpers() throws {
        let map = try scan("""
            struct Folder: Equatable { let subfolders: [Folder] }
            struct Tag: Equatable { let related: [Tag] }
            struct Doc: Equatable { let top: Folder; let view: Widget }
            """)
        let scaffold = try #require(ScaffoldFileEmitter.emit(map: map))
        #expect(scaffold.contains("zip(__genFolder(4), <#Generator<Widget>#>)"))
        #expect(declared(in: scaffold) == [
            "private func __genFolder(_ budget: Int) -> Generator<Folder, AnySequence<Any>> {",
        ])
    }

    @Test("a second run writes the same file")
    func theOutputIsStable() throws {
        let source = (0 ..< 12).map { "struct T\($0): Equatable { let kids: [T\($0)] }" }.joined(separator: "\n")
        let first = declared(in: try generated(from: source))
        let second = declared(in: try generated(from: source))
        #expect(first.count == 12)
        #expect(first == first.sorted())
        #expect(first == second)
    }
}
