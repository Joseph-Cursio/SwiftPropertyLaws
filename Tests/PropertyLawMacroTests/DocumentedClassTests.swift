import Foundation
import PropertyLawKit
import PropertyLawMacro
import Testing

// The examples in the docs of `DefensiveCopy` and `StableIdentity`, word for
// word, each with its macro. They didn't compile in Swift 6 mode, because
// neither class said it was `Sendable` (issue #247). Compiling this file is the
// proof that they do.

@DefensiveCopyTests
final class Buffer: DefensiveCopy, @unchecked Sendable {
    enum Mutation: CaseIterable, Sendable {
        case appendOne
    }

    private var bytes: [UInt8] = []

    static func == (lhs: Buffer, rhs: Buffer) -> Bool { lhs.bytes == rhs.bytes }

    static func makeProbe() -> Buffer { Buffer() }

    static func apply(_ mutation: Mutation, to target: Buffer) {
        switch mutation {
        case .appendOne: target.append(1)
        }
    }

    func append(_ byte: UInt8) { bytes.append(byte) }

    func copy() -> Buffer {
        let copy = Buffer()
        copy.bytes = bytes
        return copy
    }

    func copyUnderTest() -> Buffer { copy() }
}

@StableIdentityTests
final class Node: StableIdentity, @unchecked Sendable {
    enum Mutation: CaseIterable, Sendable {
        case relabel
    }

    let id: Int
    var label = ""

    init(id: Int) { self.id = id }

    static func == (lhs: Node, rhs: Node) -> Bool { lhs.id == rhs.id }

    static func makeProbe() -> Node { Node(id: 0) }

    static func apply(_ mutation: Mutation, to target: Node) {
        switch mutation {
        case .relabel: target.label = "x"
        }
    }

    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

struct DocumentedClassTests {

    /// So that the docs can't drift away from the code that is compiled here.
    @Test(arguments: ["DefensiveCopy", "StableIdentity"])
    func theExampleInTheDocsIsTheOneThatCompiles(protocolName: String) throws {
        let here = URL(filePath: #filePath)
        let package = here
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let docs = package.appending(path: "Sources/PropertyLawKit/Public/\(protocolName).swift")
        let lines = try String(contentsOf: docs, encoding: .utf8)
            .split(separator: "\n", omittingEmptySubsequences: false)
        let start = try #require(lines.firstIndex(of: "/// ```swift"))
        let example = lines[(start + 1)...]
            .prefix { $0 != "/// ```" }
            .map { $0.dropFirst(4) }
            .joined(separator: "\n")
        #expect(example.contains(": \(protocolName), "))
        #expect(try String(contentsOf: here, encoding: .utf8).contains("@\(protocolName)Tests\n\(example)\n"))
    }
}
