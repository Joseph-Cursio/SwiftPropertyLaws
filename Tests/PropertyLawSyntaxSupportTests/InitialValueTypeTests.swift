import PropertyLawCore
@testable import PropertyLawSyntaxSupport
import SwiftParser
import SwiftSyntax
import Testing

/// What type a property written without one is recorded with (issues #138 and #150). Each row was checked against the
/// parameter that Swift 6.3.3 and 6.4.4 give the memberwise initializer.
struct InitialValueTypeTests {

    private func members(_ body: String) throws -> [StoredMember] {
        let file = Parser.parse(source: "struct S {\n\(body)\n}")
        let structDecl = try #require(file.statements.first?.item.as(StructDeclSyntax.self))
        return MemberBlockInspector.storedMembers(in: structDecl.memberBlock)
    }

    private func typeName(of value: String, attribute: String = "") throws -> String {
        let only = try members("\(attribute) var x = \(value)")
        #expect(only.map(\.name) == ["x"])
        return try #require(only.first).typeName
    }

    @Test("a literal shows its type", arguments: [
        ("3", "Int"), ("-3", "Int"), ("+3", "Int"), ("(3)", "Int"), ("0xFF", "Int"), ("2.5", "Double"),
        ("-2.5", "Double"), ("1e3", "Double"), ("true", "Bool"), ("\"a\"", "String"), ("\"a\\(1)\"", "String"),
        ("[1, 2]", "[Int]"), ("[1, 2.5]", "[Double]"), ("[[1], [2]]", "[[Int]]"), ("[\"a\": 1]", "[String: Int]"),
        ("[\"a\": 1, \"b\": 2.5]", "[String: Double]"),
    ])
    func literals(value: String, type: String) throws {
        #expect(try typeName(of: value) == type)
    }

    @Test("a call of an initializer shows its type", arguments: [
        ("[Int]()", "[Int]"), ("[String: Int]()", "[String: Int]"), ("Set<Int>()", "Set<Int>"),
        ("[Int](repeating: 0, count: 3)", "[Int]"), ("UUID()", "UUID"), ("UUID.init()", "UUID"),
        ("Date(timeIntervalSince1970: 0)", "Date"), ("URL(string: \"a\")!", "URL"),
        ("Counter.State()", "Counter.State"),
        ("Box<Int>()", "Box<Int>"), ("Outer.Box<Int>.init()", "Outer.Box<Int>"), ("_Flags()", "_Flags"),
    ])
    func initializerCalls(value: String, type: String) throws {
        #expect(try typeName(of: value) == type)
    }

    @Test("arithmetic and a cast show the type", arguments: [
        ("60 * 60", "Int"), ("1 << 20", "Int"), ("(1 + 2) * 3", "Int"), ("~0", "Int"), ("60 * 1.5", "Double"),
        ("320 as CGFloat", "CGFloat"), ("value as! Style", "Style"), ("1 + 2 as Int8", "Int8"),
        ("[1 << 2, 3]", "[Int]"), ("Self.Kind()", "Self.Kind"),
    ])
    func arithmeticAndCasts(value: String, type: String) throws {
        #expect(try typeName(of: value) == type)
    }

    @Test("anything else is recorded with an unknown type", arguments: [
        "makeID()", "Style.regular", ".regular", "Style.make()", "Style.make().Name()", "UUID().uuidString",
        "1 + limit", "1 < 2", "1 ?? 2", "\"a\" + \"b\"", "value as? Int", "value is Int",
        "flag ? 1 : 2", "1 + 2 as? Int",
        "-limit", "-(3)", "limit", "Limit", "{ 3 }()", "Set([1, 2])", "Array(repeating: 0, count: 3)", "[:]",
        "[:]()", "[]", "[limit, 1]", "[1, \"a\"]", "[\"a\": limit]", "(1, 2)", "try! load()", "make<Int>()", "limit!",
    ])
    func unknown(value: String) throws {
        #expect(try typeName(of: value) == StoredMember.unknownTypeName)
    }

    /// In `@ScaledMetric var size = 12` the parameter is a `Double`.
    @Test("with an attribute, a number shows nothing", arguments: [
        ("12", "_"), ("-12", "_"), ("[12]", "_"), ("[12: true]", "_"), ("[true: 12]", "_"), ("12.5", "_"),
        ("true", "Bool"), ("\"a\"", "String"), ("6 * 2", "_"), ("12 as CGFloat", "CGFloat"),
    ])
    func attribute(value: String, type: String) throws {
        #expect(try typeName(of: value, attribute: "@ScaledMetric") == type)
        #expect(try typeName(of: value, attribute: "#if DEBUG\n@ScaledMetric\n#endif\n") == type)
    }

    @Test("Swift's own attributes don't hide a whole number's type", arguments: [
        "@available(macOS 15, *)", "@usableFromInline", "@_spi(Testing)", "@_documentation(visibility: internal)",
        "@unsafe", "@MainActor",
    ])
    func ownAttribute(attribute: String) throws {
        #expect(try typeName(of: "12", attribute: attribute) == "Int")
    }

    /// What a scan makes of it depends on the wrapper that it finds.
    @Test("the last attribute is the wrapper", arguments: [
        ("@Money", "Money"), ("@Logged @Shop.Money", "Shop.Money"), ("@Money @available(macOS 15, *)", "Money"),
        ("@Ranged<Int>", "Ranged<Int>"), ("@Money @_spi(Testing)", "Money"),
    ])
    func wrapper(attributes: String, name: String) throws {
        let clue = try #require(try members("\(attributes) var x = 3").first?.clue)
        #expect(clue.wrapper == StoredMember.Wrapper(name: name, typeIfGeneric: "Int", typeIfUnknown: nil))
        let fraction = try #require(try members("\(attributes) var x = 0.5").first?.clue?.wrapper)
        #expect(fraction.typeIfUnknown == "Double")
    }

    @Test("the access level is recorded, and a `let` with a value still isn't")
    func access() throws {
        let parsed = try members("""
        private var cache = 0
        fileprivate var token = makeID()
        private(set) var hits = 0
        let version = 1
        static var shared = 0
        var observed = 0 { didSet { } }
        """)
        #expect(parsed.map(\.name) == ["cache", "token", "hits", "observed"])
        #expect(parsed.map(\.typeName) == ["Int", "_", "Int", "Int"])
        #expect(parsed.map(\.accessLevel) == [.private, .fileprivate, .internal, .internal])
    }

    @Test("each name of a tuple pattern is recorded")
    func tuplePattern() throws {
        let parsed = try members("""
        var (a, (b, _)) = (1, ("x", 2.5))
        var (c, d) = makePair()
        """)
        #expect(parsed.map(\.name) == ["a", "b", "c", "d"])
        #expect(parsed.map(\.typeName) == ["Int", "String", "_", "_"])
    }

    /// Swift's `==` passes over a `lazy` property. A private one still narrows the initializer.
    @Test("a `lazy` property is recorded only if it is private")
    func lazyProperties() throws {
        let parsed = try members("""
        lazy var total = compute()
        lazy var typed: Int = 3
        private lazy var cache = 0
        fileprivate lazy var other: Int = 0
        """)
        #expect(parsed.map(\.name) == ["cache", "other"])
    }

    /// Like `@State private var isOn = false`. Without a value it is a parameter, and a private one.
    @Test("a private property with an attribute and a value is no parameter")
    func privateWrapped() throws {
        let parsed = try members("""
        @State private var isOn = false
        @State private var count: Int = 0
        @State fileprivate var name = ""
        @State private var needed: Int
        @State var open = false
        @available(macOS 15, *) private var cache = 0
        """)
        #expect(parsed.map(\.name) == ["needed", "open", "cache"])
    }
}
