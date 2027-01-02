import PropertyLawCore
@testable import PropertyLawDiscoveryTool
import Testing

/// `struct Settings: Codable` compiles, and `checkCodablePropertyLaws` for it
/// doesn't, because the check compares values. One such call stops the whole
/// test target from building (issue #122).
struct EquatableRequirementTests {

    @Test(arguments: [
        "Codable", "RawRepresentable", "LosslessStringConvertible", "Semigroup", "Monoid",
        "CommutativeMonoid", "Group", "Semilattice", "Ring",
    ])
    func aTypeThatIsNotEquatableGetsNoCheckThatComparesIt(protocolName: String) throws {
        let map = try scan("struct Settings: \(protocolName) { let volume: Int }")
        #expect(map.entries.isEmpty)
        #expect(map.skippedTypes.map(\.typeName) == ["Settings"])
        #expect(map.skippedTypes.first?.explanation
            == "no `Equatable` conformance found — the check for \(protocolName) compares values")
    }

    /// The other checks don't ask for `Equatable`, or their protocol brings it.
    @Test func theOtherChecksStay() throws {
        let others = Set(KnownProtocol.allCases)
            .subtracting(KnownProtocol.needEquatableBesides).subtracting(KnownProtocol.unemittable)
        for other in others.sorted(by: { $0.rawValue < $1.rawValue }) {
            let map = try scan("struct Settings: \(other.declarationName) { let volume: Int }")
            #expect(try checks(of: "Settings", in: map) == [other])
        }
    }

    @Test(arguments: namesWithEquatable.sorted())
    func aStandardProtocolThatRefinesEquatableSuppliesIt(name: String) throws {
        let map = try scan("struct Settings: Codable, \(name) { let volume: Int }")
        #expect(try checks(of: "Settings", in: map).contains(.codable))
    }

    /// Or the macro and discovery would never leave anything out.
    @Test(arguments: KnownProtocol.namesWithoutEquatable.sorted())
    func aStandardProtocolThatDoesNotRefineItDoesNot(name: String) throws {
        let map = try scan("struct Settings: \(name), Codable { let volume: Int }")
        let entry = map.entries.first { $0.typeName == "Settings" }
        #expect(entry?.conformances.contains(.codable) != true)
    }

    @Test func noNameIsInBothLists() {
        #expect(namesWithEquatable.isDisjoint(with: KnownProtocol.namesWithoutEquatable))
        for known in KnownProtocol.allCases {
            let isListed = namesWithEquatable.contains(known.declarationName)
                != KnownProtocol.namesWithoutEquatable.contains(known.declarationName)
            #expect(isListed, "\(known.declarationName)")
        }
    }

    @Test(arguments: [
        "Equatable", "Hashable", "Comparable", "Strideable", "SetAlgebra", "OptionSet", "Swift.Equatable",
        "Hashable & Sendable", "Sendable&Hashable", "FormatStyle", "@retroactive Equatable",
        "nonisolated Equatable", "@preconcurrency Equatable", "(Equatable)", "Sendable & /* both */ Hashable",
    ])
    func equatableCountsHoweverItIsWritten(name: String) throws {
        let inClause = try scan("struct Settings: Codable, \(name) { let volume: Int }")
        #expect(try checks(of: "Settings", in: inClause).contains(.codable))
        let inExtension = try scan("struct Settings: Codable { let volume: Int }\nextension Settings: \(name) {}")
        #expect(try checks(of: "Settings", in: inExtension).contains(.codable))
    }

    @Test(arguments: [
        "protocol Entity: Equatable {}",
        "protocol Entity where Self: Hashable {}",
        "protocol Keyed: Comparable {}\nprotocol Named: Keyed {}\nprotocol Entity: Sendable, Named {}",
        "typealias Entity = Hashable & Sendable",
        "typealias Entity = Keyed\nprotocol Keyed: Equatable {}",
    ])
    func aProtocolOfYourOwnSuppliesIt(declarations: String) throws {
        let source = "struct User: Entity, Codable { let id: Int }"
        #expect(try checks(of: "User", in: scan(declarations + "\n" + source)) == [.codable])
        let imported = try scan("import Core\n" + source, context: declarations)
        #expect(try checks(of: "User", in: imported) == [.codable])
    }

    @Test(arguments: [
        "protocol Entity {}",
        "protocol Entity: Sendable { associatedtype Key: Equatable }",
        "protocol Entity: Keyed {}\nprotocol Keyed: Entity {}",
        "protocol Entity: ~Copyable, Swift.Sendable {}",
        "protocol Entity where Self: Sendable {}",
        "typealias Entity = Sendable",
    ])
    func aProtocolThatDoesNotRefineItDoesNot(declarations: String) throws {
        let map = try scan(declarations + "\nstruct User: Entity, Codable { let id: Int }")
        #expect(map.entries.isEmpty)
        #expect(map.skippedTypes.map(\.typeName) == ["User"])
    }

    @Test func aSubclassGetsItFromItsSuperclass() throws {
        let map = try scan("""
        class Shape: Equatable, @unchecked Sendable { static func == (a: Shape, b: Shape) -> Bool { true } }
        class Round: Shape {}
        final class Circle: Round, Codable, @unchecked Sendable {}
        final class Label: NSObject, Codable, @unchecked Sendable {}
        class Plain {}
        final class Square: Plain, Codable, @unchecked Sendable {}
        """)
        #expect(try checks(of: "Circle", in: map) == [.codable])
        #expect(try checks(of: "Label", in: map) == [.codable])
        #expect(map.skippedTypes.map(\.typeName) == ["Square"])
    }

    /// The scan can't tell, so the check stays: UIKit's class may well be
    /// `Equatable`, and its author couldn't write the word on a subclass.
    @Test(arguments: [
        "final class Button: UIControl, Codable {}",
        "struct Button: Codable, SomeFramework.Styled {}",
        "protocol Styled: Themed {}\nstruct Button: Codable, Styled {}",
        "@Value struct Button: Codable {}",
        "@Value class Base {}\nfinal class Button: Base, Codable {}",
        "#if DEBUG\nextension Button: Equatable {}\n#endif\nstruct Button: Codable {}",
        "#if DEBUG\nprotocol Styled: Equatable {}\n#endif\nprotocol Styled {}\nstruct Button: Codable, Styled {}",
        """
        class Base<Label> {}
        extension Base: Equatable where Label: Equatable {}
        final class Button: Base<Int>, Codable, Sendable {}
        """,
        "enum Button: Codable {\n#if DEBUG\ncase big\n#endif\n}",
        "enum Button: Codable {\n#if DEBUG\n#if os(macOS)\ncase big\n#endif\n#endif\n}",
        "struct Button: Codable {}\nextension Module.Button: Equatable {}",
        "struct Button: Codable {}\ntypealias Key = Knob\ntypealias Knob = Button\nextension Key: Equatable {}",
        "class Base {}\nextension Base: Equatable {}\nfinal class Button: Base, Codable, Sendable {}",
        "#if os(Linux)\nprotocol FormatStyle {}\n#endif\nstruct Button: Codable, FormatStyle {}",
        "protocol FormatStyle {}\nstruct Button: Codable, Foundation.FormatStyle {}",
        "#if DEBUG\n@Value\n#endif\nstruct Button: Codable {}",
        "protocol Styled where `Self`: Equatable {}\nstruct Button: Codable, Styled {}",
        "distributed actor Button: Codable {}",
        "#if DEBUG\nenum Button { case big, small }\n#endif\nextension Button: Codable {}",
        "struct Button: Codable {}\nextension `Button`: Equatable {}",
        "class `Base`: Equatable {}\nfinal class Button: Base, Codable, Sendable {}",
    ])
    func aTypeThatMayBeEquatableKeepsItsCheck(source: String) throws {
        #expect(try checks(of: "Button", in: scan(source)).contains(.codable))
    }

    /// Swift's own attributes, `#if` around something other than a case, and an
    /// extension of another type say nothing about `Equatable`.
    @Test(arguments: [
        "@available(macOS 14, *) @frozen @MainActor @_spi(Tests) struct Button: Codable {}",
        "enum Button: Codable {\ncase big(Int)\n#if DEBUG\nvar isBig: Bool { true }\n#endif\n}",
        "struct Button: Codable {}\nenum Theme { struct Button {} }\nextension Theme.Button: Equatable {}",
        "struct Button: Codable {}\nfunc press() { struct Button: Equatable {} }",
        "struct Button: Codable {}\ntypealias Loop = Loop\nextension Loop: Equatable {}",
        "protocol Styled {}\nenum Theme { protocol Styled: Equatable {} }\nstruct Button: Codable, Styled {}",
        "actor Theme {}\nstruct Button: Codable {}",
        "#if DEBUG\n#endif\nprotocol FormatStyle {}\nstruct Button: Codable, FormatStyle {}",
        "protocol Styled where Key: Equatable { associatedtype Key }\nstruct Button: Codable, Styled {}",
        "var one: Int { struct Button: Equatable {}; return 1 }\nstruct Button: Codable {}",
        "struct Button: (Sendable), Codable {}",
        "@objcMembers final class Button: Codable, Sendable {}",
        "@Observable final class Button: Codable, Sendable {}",
        "struct Button: Foundation.LocalizedError, Codable {}",
        "@MainActor struct Button: @preconcurrency CustomStringConvertible, Codable {}",
        "@MainActor struct Button: nonisolated CustomStringConvertible, Codable {}",
        "enum Theme { struct Error: Equatable {} }\nstruct Button: Swift.Error, Codable {}",
        "enum Theme { protocol ParseStrategy {} }\nstruct Button: Theme.ParseStrategy, Codable {}",
        "struct Theme { init() { struct Button: Equatable {} } }\nstruct Button: Codable {}",
        """
        struct Theme { subscript(i: Int) -> Int { struct Button: Equatable {}; return i } }
        struct Button: Codable {}
        """,
    ])
    func whatSaysNothingAboutEquatableIsNoReasonToKeepIt(source: String) throws {
        #expect(try scan(source).skippedTypes.map(\.typeName) == ["Button"])
    }

    @Test func anEnumWithoutAssociatedValuesIsEquatableByItself() throws {
        let map = try scan("""
        enum Raw: String, Codable { case small, large }
        enum Plain: Codable { case small, large }
        enum Payload: Codable { case small, other(Int) }
        enum Caseless: Codable {}
        """)
        #expect(map.entries.map(\.typeName) == ["Plain", "Raw"])
        #expect(map.skippedTypes.map(\.typeName) == ["Caseless", "Payload"])
    }

    /// Nothing is known about a type that is only extended here.
    @Test func aTypeDeclaredElsewhereKeepsItsCheck() throws {
        #expect(try checks(of: "Token", in: scan("extension Token: Codable {}")) == [.codable])
    }

    @Test func aTypeKeepsItsOtherChecks() throws {
        let fixture = try Fixture(files: [
            "Module.swift": "struct Settings: Codable, Ring, Identifiable { let id: Int }",
        ])
        defer { fixture.remove() }
        let map = ModuleScanner.scan(sourceFiles: fixture.sourcePaths)
        #expect(map.skippedTypes.isEmpty)
        #expect(try checks(of: "Settings", in: map) == [.identifiable])
        let reason = "no `Equatable` conformance found — the checks for Codable, Ring compare values"
        let generated = GeneratedFileEmitter.emit(target: "Module", map: map)
        #expect(generated.contains(" (primary)\n// Left out: \(reason)\n@Suite struct SettingsPropertyLawTests {"))
        let invocation = try ToolInvocation(arguments: fixture.arguments(output: "/out.swift"))
        let summary = PropertyLawDiscoveryTool.summaryLines(invocation: invocation, map: map, suppressions: [])
        #expect(summary.contains("  types with a check left out (1):"))
        #expect(summary.contains("    - Settings: \(reason)"))
    }

    /// `--advisory` took a check left out for a protocol not declared.
    @Test(arguments: ["Codable", "Codable, Identifiable"])
    func adviceDoesNotSuggestWhatTheTypeDeclares(clause: String) throws {
        let map = try scan("""
        struct Settings: \(clause) {
            let id: Int
            init(from decoder: any Decoder) throws { id = 1 }
            func encode(to encoder: any Encoder) throws {}
            static func == (a: Settings, b: Settings) -> Bool { true }
        }
        """)
        #expect(AdvisorySuggester.suggest(from: map).map(\.suggestedProtocol) == [.equatable])
    }
}
