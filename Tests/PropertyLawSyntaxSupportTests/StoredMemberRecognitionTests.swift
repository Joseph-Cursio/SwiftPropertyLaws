import PropertyLawCore
@testable import PropertyLawSyntaxSupport
import SwiftParser
import SwiftSyntax
import Testing

/// Which bindings `MemberBlockInspector` counts as stored. The synthesized
/// memberwise initializer takes every stored property, so a stored property
/// missing from the shape makes a derived `Type(…)` call omit an argument —
/// and an empty shape reads as a stateless type constructible with `Type()`.
struct StoredMemberRecognitionTests {

    private func members(_ source: String) throws -> [StoredMember] {
        let file = Parser.parse(source: source)
        let structDecl = try #require(
            file.statements.compactMap { $0.item.as(StructDeclSyntax.self) }.first
        )
        return MemberBlockInspector.storedMembers(in: structDecl.memberBlock)
    }

    @Test("an observed property is stored")
    func observedPropertyIsStored() throws {
        let parsed = try members("""
        struct S {
            var count: Int { didSet { print(count) } }
            var label: String = "" { willSet { } didSet { } }
        }
        """)
        #expect(parsed.map(\.name) == ["count", "label"])
        #expect(parsed.map(\.typeName) == ["Int", "String"])
    }

    @Test("computed properties are still skipped")
    func computedPropertiesAreSkipped() throws {
        let parsed = try members("""
        struct S {
            var bare: Int { 1 }
            var getter: Int { get { 1 } }
            var both: Int { get { 1 } set { } }
            let stored: Int
        }
        """)
        #expect(parsed.map(\.name) == ["stored"])
    }

    /// A type property belongs to no instance, so the memberwise initializer
    /// does not take it.
    @Test("static and class properties are not stored")
    func typePropertiesAreSkipped() throws {
        let parsed = try members("""
        struct S {
            static let shared: Int = 0
            class var label: String = ""
            let stored: Int
        }
        """)
        #expect(parsed.map(\.name) == ["stored"])
    }

    /// The memberwise initializer has no parameter for one. The `var` and the
    /// second `let` on a line are the controls.
    @Test("a `let` that already has a value is not recorded")
    func initializedConstantsAreSkipped() throws {
        let parsed = try members("""
        struct S {
            let version: Int = 1
            private let note: String = "fixed"
            let (low, high): (Int, Int) = (0, 9)
            let scale: Double = 2, count: Int
            var limit: Int = 4
        }
        """)
        #expect(parsed.map(\.name) == ["count", "limit"])
    }

    /// Swift gives a property with no type and no value the next type written on
    /// the line (issue #137).
    @Test("properties that share one written type are all recorded with it")
    func sharedTypeReachesEveryProperty() throws {
        let parsed = try members("""
        struct S {
            let x, y, z: Int
            private var low, high: Double, name, note: String
        }
        """)
        #expect(parsed.map(\.name) == ["x", "y", "z", "low", "high", "name", "note"])
        #expect(parsed.map(\.typeName) == ["Int", "Int", "Int", "Double", "Double", "String", "String"])
        #expect(parsed.map(\.accessLevel) == [
            .implicit, .implicit, .implicit, .private, .private, .private, .private
        ])
    }

    /// `title` and `second` are `String`s. Taking the `Int` after them would be
    /// wrong, and so would passing it on to `first`, which Swift refuses.
    @Test("a property with its own value takes no type from the next one")
    func valueEndsTheSharedType() throws {
        let parsed = try members("""
        struct S {
            var title = "", count: Int
            var first, second = "", third: Int
        }
        """)
        #expect(parsed.map(\.name) == ["title", "count", "second", "third"])
        #expect(parsed.map(\.typeName) == ["String", "Int", "String", "Int"])
    }

    @Test("a tuple pattern records one member per element")
    func tuplePatternIsSplit() throws {
        let parsed = try members("""
        struct S {
            let (x, y): (Int, String)
            var (a, (b, c)): (Bool, (Int8, Int16))
        }
        """)
        #expect(parsed.map(\.name) == ["x", "y", "a", "b", "c"])
        #expect(parsed.map(\.typeName) == ["Int", "String", "Bool", "Int8", "Int16"])
    }

    @Test("a tuple pattern that does not line up with its type records nothing guessed")
    func mismatchedTuplePatternIsNotGuessed() throws {
        let parsed = try members("""
        struct S {
            let (x, _): (Int, String)
            let (p, q): (Int, String, Bool)
        }
        """)
        #expect(parsed.map(\.name) == ["x"])
    }
}
