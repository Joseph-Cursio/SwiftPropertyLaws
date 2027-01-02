import PropertyLawCore
@testable import PropertyLawDiscoveryTool
import Testing

/// Discovery leaves a check out only when it is sure that the type isn't
/// `Equatable`. So it must not take one name for another: a check left out by
/// mistake is one that nobody misses.
struct EquatableNameTests {

    /// A declaration of the module's own hides the standard library's and a
    /// dependency's, but not one inside another type.
    @Test func aProtocolNamedLikeAStandardOneIsJudgedByItsOwnClause() throws {
        let source = "\nstruct Settings: Codable, FormatStyle { let volume: Int }"
        #expect(try scan("protocol FormatStyle {}" + source).entries.isEmpty)
        #expect(try scan("typealias FormatStyle = Sendable" + source).entries.isEmpty)
        let context = "public protocol FormatStyle: Equatable {}"
        #expect(try scan("import Core\nprotocol FormatStyle {}" + source, context: context).entries.isEmpty)
        #expect(try checks(of: "Settings", in: scan("struct Text { class FormatStyle {} }" + source)) == [.codable])
    }

    /// Two nested classes may share a name, and a clause may mean either.
    @Test func aNameThatMayMeanTwoClassesKeepsTheCheck() throws {
        let map = try scan("""
        enum One { class Base: Equatable, @unchecked Sendable {} }
        enum Two { class Base {} }
        enum Three { class Plain {} }
        final class Child: Two.Base, Codable, @unchecked Sendable {}
        final class Other: Three.Plain, Codable, @unchecked Sendable {}
        """)
        #expect(try checks(of: "Child", in: map) == [.codable])
        #expect(map.skippedTypes.map(\.typeName) == ["Other"])
    }

    /// A typealias or the module's name can stand in an extension's name, and in
    /// the name of the type around a declaration.
    @Test(arguments: [
        "struct Button: Codable {}\nenum Theme { typealias Knob = Button }\nextension Theme.Knob: Equatable {}",
        """
        struct Button: Codable {}
        enum Theme { typealias Button = Main.Button }
        extension Theme.Button: Equatable {}
        """,
        """
        struct Button: Codable {}
        enum Theme { struct Knob {}
        typealias Button = Knob }
        extension Button: Equatable {}
        """,
        """
        struct Button: Codable {}
        #if DEBUG
        typealias Key = Button
        #else
        typealias Key = Knob
        #endif
        struct Knob {}
        extension Key: Equatable {}
        """,
        "class Base {}\ntypealias Top = Base\nextension Top: Equatable {}\nclass Button: Base, Codable, Sendable {}",
        "private enum Main { struct Button {} }\nstruct Button: Codable {}\nextension Main.Button: Equatable {}",
        """
        #if DEBUG
        enum Main { struct Button {} }
        #endif
        struct Button: Codable {}
        extension Main.Button: Equatable {}
        """,
        """
        struct Button: Codable {}
        enum Theme { struct Key {} }
        #if DEBUG
        typealias Look = Main
        #else
        enum Look { struct Button {} }
        #endif
        extension Look.Button: Equatable {}
        """,
        "struct Group: Equatable {}\ntypealias Button = Group\nextension Button: Codable {}",
    ])
    func anExtensionMayNameTheTypeInAnotherWay(source: String) throws {
        #expect(try checks(of: "Button", in: scan(source)).contains(.codable))
    }

    @Test(arguments: [
        ("Short", "enum Real {}\ntypealias Short = Real\nextension Short {", "Real"),
        ("Main.Order", "enum Order {}\nextension Main.Order {", "Order"),
        ("Swift.String", "extension Swift.String {", "String"),
        ("[Int]", "extension [Int] {", "Array"),
    ])
    func theTypeAroundItMayBeNamedInAnotherWay(name: String, declaration: String, otherName: String) throws {
        let source = "\(declaration) struct Line: Codable {} }\n"
        #expect(try scan(source).skippedTypes.map(\.typeName) == ["\(name).Line"])
        let map = try scan(source + "extension \(otherName).Line: Equatable {}")
        #expect(try checks(of: "\(name).Line", in: map).contains(.codable))
    }

    /// Following these word by word never ended: the name grew with each step.
    @Test(.timeLimit(.minutes(1)), arguments: [
        ("typealias Locale = Foundation.Locale.Language\nextension Locale {}", ""),
        ("typealias One = Two\ntypealias Two = One\nextension One: Sendable {}", ""),
        ("", """
        enum One { struct A {} }
        typealias Two = One.A
        enum Two { struct B {} }
        typealias One = Two.B
        extension One {}
        """),
    ])
    func typealiasesThatLeadToThemselvesEnd(source: String, context: String) throws {
        let map = try scan(source + "\nstruct Button: Codable {}", context: context)
        #expect(map.skippedTypes.map(\.typeName) == ["Button"])
    }

    /// A dependency often has a type or protocol of the same name.
    @Test(arguments: [
        "class Entity {}", "public protocol Entity {}", "public enum Storage { public class Entity {} }",
    ])
    func aDependencysNamesakeDoesNotHideWhatTheTargetDeclares(context: String) throws {
        let source = "protocol Entity: Equatable {}\nstruct User: Entity, Codable { let id: Int }"
        #expect(try checks(of: "User", in: scan(source, context: context)) == [.codable])
    }

    /// Whatever the target's own protocols of the same names say.
    @Test(arguments: [
        ("import Core\nprotocol Base {}\nstruct User: Base, Entity, Codable {}",
         "public protocol Entity: Base {}\npublic protocol Base: Equatable {}"),
        ("import Core\npublic protocol Styled {}\nstruct User: Entity, Codable {}",
         "public protocol Entity: Styled {}"),
        ("struct User: Outer.Identifiable, Codable {}",
         "public enum Outer {}\npublic extension Outer { protocol Identifiable: Equatable {} }"),
        ("struct User: Codable {}\nextension Main.User: Equatable {}", "struct Main { struct User {} }"),
        ("import Core\nstruct User: Styled, Codable {}", "typealias Styled = Sendable"),
        ("struct User: FormatStyle, Codable {}", "public protocol FormatStyle {}"),
        ("import Core\nstruct User: Group, Codable {}", "package protocol Group: Equatable {}"),
        ("#if os(Linux)\nstruct User {}\n#endif\nextension User: Codable {}",
         "public struct User: Equatable, Sendable {}"),
        ("struct User: Codable {}\nextension User: Equatable {}",
         "public struct Token {}\npublic typealias User = Token"),
    ])
    func aDependencysDeclarationsAreNotMixedUpWithTheTargets(source: String, context: String) throws {
        #expect(try checks(of: "User", in: scan(source, context: context)).contains(.codable))
    }

    /// `Error` in the dependency is Swift's, and not the target's.
    @Test func aDependencyDoesNotSeeWhatTheTargetDeclares() throws {
        let source = "import Core\npublic protocol Error: Equatable {}\nstruct User: Entity, Codable {}"
        #expect(try scan(source, context: "public protocol Entity: Error {}").skippedTypes.map(\.typeName) == ["User"])
    }

    /// `Entity` there is `Host.Entity`.
    @Test func aNameInsideAnotherTypeMayMeanOneOfItsOwn() throws {
        let source = "protocol Entity {}\nextension Host { struct User: Entity, Codable {} }"
        let map = try scan(source, context: "public enum Host { public typealias Entity = Equatable }")
        #expect(try checks(of: "Host.User", in: map) == [.codable])
    }

    @Test(arguments: ["open class Base {}", "public class Base {}"])
    func aDependencysClassWithoutEquatableDoesNotSupplyIt(context: String) throws {
        for name in ["Base", "Core.Base"] {
            let source = "import Core\nfinal class User: \(name), Codable, Sendable {}"
            #expect(try scan(source, context: context).entries.isEmpty)
        }
    }

    /// `Base` may be a class of a framework: the dependency's is seen only in a
    /// file that imports it.
    @Test(arguments: [
        "import UIKit\nfinal class User: Base, Codable {}",
        "import Core\nimport UIKit\nfinal class User: UIKit.Base, Codable {}",
        "import UIKit\nenum Theme { final class User: Base, Codable {} }",
        "import UIKit\nimport struct Core.Token\nfinal class User: Base, Codable {}",
        "import Core\nimport class UIKit.Base\nfinal class User: Base, Codable {}",
        "#if os(Linux)\nimport Core\n#else\nimport UIKit\n#endif\nfinal class User: Base, Codable {}",
        "import Core\n#if os(iOS)\nimport class UIKit.Base\n#endif\nfinal class User: Base, Codable {}",
    ])
    func aFrameworksClassIsNotTakenForADependencys(source: String) throws {
        let map = try scan(source, context: "public class Base {}\npublic enum Theme { public class Base {} }")
        #expect(map.skippedTypes.isEmpty)
    }

    @Test(arguments: [
        "package class Base {}",
        "@_spi(Testing) public class Base {}",
        "@available(*, unavailable) public class Base {}",
        "@_spi(Testing) public extension Theme { class Base {} }\npublic enum Theme {}",
    ])
    func aClassForSomeModulesOnlyIsNotTakenForAFrameworks(declaration: String) throws {
        let source = "import Core\nimport UIKit\nenum Theme { final class User: Base, Codable {} }"
        #expect(try scan(source, context: declaration).skippedTypes.isEmpty)
    }

    @Test func aClassImportedByItselfDecides() throws {
        let source = "import class Core.Base\nfinal class User: Base, Codable {}"
        #expect(try scan(source, context: "public class Base {}").skippedTypes.map(\.typeName) == ["User"])
    }

    @Test func aPrivateProtocolDecidesInItsOwnFile() throws {
        let map = try scan("private protocol Named {}\nstruct User: Named, Codable {}")
        #expect(map.skippedTypes.map(\.typeName) == ["User"])
    }

    /// There, the name means something in a module that wasn't read.
    @Test(arguments: [
        ("Styled", "private protocol Styled {}"),
        ("Styled", "fileprivate protocol Styled {}"),
        ("FormatStyle", "private protocol FormatStyle {}"),
        ("FormatStyle", "private typealias FormatStyle = Sendable"),
    ])
    func aPrivateProtocolDecidesNothingInOtherFiles(name: String, declaration: String) throws {
        let fixture = try Fixture(files: ["A.swift": declaration, "B.swift": "struct User: \(name), Codable {}"])
        defer { fixture.remove() }
        let map = ModuleScanner.scan(sourceFiles: fixture.sourcePaths)
        #expect(try checks(of: "User", in: map) == [.codable])
    }

    /// `Entity` is one thing in `Host`, and another at the top level.
    @Test func aNameIsLookedUpAgainInsideAnotherType() throws {
        let map = try scan("""
        protocol Entity {}
        enum Host { protocol Entity: Equatable {}
            class Base: Entity {} }
        final class User: Host.Base, Entity, Codable, @unchecked Sendable {}
        """)
        #expect(try checks(of: "User", in: map) == [.codable])
    }

    @Test func aTypeKeepsItsPlaceAndItsBackticks() throws {
        let map = try scan("""
        struct `Default`: Codable {}
        enum One { class Base {}
            enum Two { final class User: Base, Codable, @unchecked Sendable {} } }
        """)
        #expect(map.skippedTypes.map(\.typeName) == ["One.Two.User", "`Default`"])
    }

    /// Its declaration was read, though its name can't be used in another file.
    @Test func aTypeInsideAPrivateOneIsRead() throws {
        let map = try scan("private final class Order { struct Line: Codable {} }")
        #expect(map.skippedTypes.map(\.typeName).contains("Order.Line"))
    }

    /// Each used to be compared with every other one, for every type.
    @Test(.timeLimit(.minutes(1))) func manyTypesOfOneNameTakeLittleTime() throws {
        let source = (0 ..< 300).map { index in
            """
        enum N\(index) { class Base {}
        final class Item: Base, Codable {} }
        extension N\(index).Base: Sendable {}
        """
        }
        #expect(try scan(source.joined(separator: "\n")).skippedTypes.count == 300)
    }

    @Test func aPublicExtensionMakesWhatIsInItPublic() throws {
        let context = "public enum Outer {}\npublic extension Outer { protocol Named {} }"
        #expect(try scan("import Core\nstruct User: Outer.Named, Codable {}", context: context).entries.isEmpty)
    }

    /// A macro on `Theme` may add another one to `Button`.
    @Test func aMacroOnTheTypeAroundItKeepsTheCheck() throws {
        let map = try scan("""
        @Value enum Theme { struct Button: Codable {} }
        enum Kind {}
        @Value extension Kind { struct Button: Codable {} }
        struct Knob: Codable {}
        """)
        #expect(map.entries.map(\.typeName).contains("Theme.Button"))
        #expect(map.entries.map(\.typeName).contains("Kind.Button"))
        #expect(map.skippedTypes.map(\.typeName) == ["Knob"])
    }

    @Test func aDependencyCannotMakeTheTargetsTypeEquatable() throws {
        let context = """
        public protocol Entity: Equatable {}
        public struct User {}
        extension User: Equatable {}
        public typealias User2 = User
        """
        let source = """
        protocol Entity {}
        struct User: Entity, Codable { let id: Int }
        struct User2: Codable { let id: Int }
        """
        #expect(try scan(source, context: context).skippedTypes.map(\.typeName) == ["User", "User2"])
    }

    /// `FormatStyle` here is Foundation's: the dependency's can't be seen.
    @Test func aDependencysInternalNamesakeDoesNotHideAStandardProtocol() throws {
        let source = "import Core\nstruct Price: FormatStyle, Codable {}\nfinal class Page: UIView, Codable {}"
        let map = try scan(source, context: "protocol FormatStyle {}\nclass UIView {}")
        #expect(map.entries.map(\.typeName) == ["Page", "Price"])
    }

    @Test func aTypealiasOfTheTargetDoesNotRedirectADependencysExtension() throws {
        let context = "public struct Token: Sendable {}\nextension Token: Equatable {}\npublic typealias Key = Token"
        let source = "extension Token: Codable {}\nstruct Mine: Codable {}\ntypealias Token2 = Mine\nextension Key {}"
        let map = try scan(source, context: context)
        #expect(try checks(of: "Token", in: map).contains(.codable))
        #expect(map.skippedTypes.map(\.typeName) == ["Mine"])
    }
}
