import PropertyLawCore
@testable import PropertyLawDiscoveryTool
import Testing

/// A type of the target and one of a dependency with the same name are two
/// types, and nothing of one belongs to the other.
struct DependencyNamesakeTests {

    /// The PRD §8 Pass 1 shape. Sitrep declares its own `Node`, and its
    /// dependency Yams declares an unrelated `Node` that is `Hashable` and
    /// `Comparable`. Inside the target the name means the target's type, so
    /// none of the dependency's conformances or provenance belong to it.
    @Test("a dependency's namesake lends the target type nothing")
    func namesakeLendsNoConformances() {
        let map = ScannedPackage.scan(
            target: """
            public struct Node: Equatable, Sendable {
                public let name: String
            }
            """,
            library: """
            public enum Node: Hashable, Comparable, Sendable {
                case scalar(String)
                public static func < (lhs: Node, rhs: Node) -> Bool { false }
            }
            extension Node: CustomStringConvertible {
                public var description: String { "" }
            }
            """
        )
        guard let node = map.entries.first(where: { $0.typeName == "Node" }) else {
            Issue.record("Node should be an entry")
            return
        }
        #expect(node.conformances == [.equatable])
        #expect(node.provenances.map(\.filePath).allSatisfy { !$0.contains("Library") })
    }

    /// Members used to survive only by walk order, and only when the target's
    /// list was non-empty: the last *non-empty* list won, so a memberless target
    /// type took its namesake's members and derived `Token(raw:)`, which does
    /// not exist.
    @Test("a memberless target type does not take its namesake's members")
    func memberlessTargetKeepsItsOwnShape() {
        let map = ScannedPackage.scan(
            target: "public struct Token: Equatable, Sendable {}",
            library: """
            public struct Token: Sendable {
                public let raw: String
            }
            """
        )
        #expect(map.shapesByName["Token"]?.storedMembers.isEmpty == true)
        guard case .initializerBased(let arguments) = map.entries
            .first(where: { $0.typeName == "Token" })?.derivationStrategy else {
            Issue.record("expected the stateless `Token()` derivation")
            return
        }
        #expect(arguments.isEmpty)
    }

    /// `Node.Scalar` in the dependency belongs to the dependency's `Node`,
    /// whether it is declared inside it, inside an extension of it, or
    /// extended by its dotted name.
    @Test("types nested in a hidden namesake are hidden with it")
    func nestedInNamesakeIsHidden() {
        let map = ScannedPackage.scan(
            target: "public struct Node: Equatable, Sendable { public let a: Int }",
            library: """
            public enum Node: Hashable, Sendable {
                case scalar
                public struct Scalar: Hashable, Sendable { public let value: String }
            }
            extension Node {
                public struct Mapping: Hashable, Sendable { public let count: Int }
            }
            extension Node.Sequence: CustomStringConvertible {
                public var description: String { "" }
            }
            """
        )
        #expect(map.shapesByName["Node.Scalar"] == nil)
        #expect(map.shapesByName["Node.Mapping"] == nil)
        #expect(map.shapesByName["Node.Sequence"] == nil)
    }

    /// A typealias names a type too. Left in, the dependency's `Node = String`
    /// would resolve a target member typed `Node` as a `String`.
    @Test("a dependency's typealias of a target type's name doesn't replace it")
    func namesakeAliasLosesToTheTarget() {
        let map = ScannedPackage.scan(
            target: """
            struct Node: Equatable { let a: Int }
            struct Tree: Equatable { let root: Node }
            """,
            library: "public typealias Node = String"
        )
        let output = GeneratedFileEmitter.emit(target: "M", map: map)
        #expect(output.contains("Gen<Int>.int().map { Node(a: $0) }.map { Tree(root: $0) }"))
    }

    /// Hiding is by qualified name. The target's `Outer.Node` says nothing
    /// about a top-level `Node`, which here is the dependency's type the target
    /// extends, so its declaration must still arrive.
    @Test("a namesake nested elsewhere in the target hides nothing")
    func nestedTargetTypeHidesNoTopLevelNamesake() {
        let map = ScannedPackage.scan(
            target: """
            public struct Outer: Equatable, Sendable {
                public struct Node: Equatable, Sendable { public let a: Int }
                public let a: Int
            }
            extension Node: CustomStringConvertible {
                public var description: String { "" }
            }
            """,
            library: """
            public struct Node: Hashable, Sendable {
                public let b: String
            }
            """
        )
        guard let node = map.entries.first(where: { $0.typeName == "Node" }) else {
            Issue.record("the extended dependency type should be an entry")
            return
        }
        #expect(node.conformances.contains(.hashable))
        #expect(map.entries.contains { $0.typeName == "Outer.Node" })
    }
}
