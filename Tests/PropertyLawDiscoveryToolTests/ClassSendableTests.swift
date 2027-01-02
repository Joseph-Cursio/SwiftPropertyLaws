import PropertyLawCore
@testable import PropertyLawDiscoveryTool
import Testing

/// Every check asks for `Sendable`, and Swift never infers it for a class that
/// isn't on a global actor (issue #126).
struct ClassSendableTests {

    /// Nothing that any of these says can bring `Sendable`.
    @Test(arguments: [
        "final class Counter: Equatable {}",
        "package final class Counter: Equatable {}",
        "class Counter: Hashable, Comparable, Identifiable, CustomStringConvertible {}",
        "class Counter: Codable {}",
        "class Base {}\nfinal class Counter: Base, Equatable {}",
        "class Counter: NSObject, NSCopying, Codable {}",
        "class Counter: ObjectiveC.NSObject, Codable {}",
        "class Counter: OptionSet, Equatable {}",
        "class Counter: ValueSemantic, Equatable {}",
        "protocol Model: Equatable {}\nclass Counter: Model, Hashable {}",
        "@objcMembers @Observable final class Counter: Equatable {}",
        "class Counter: Equatable {}\n@MainActor extension Counter {}",
        "@MainActor enum Theme {}\nclass Counter: Equatable {}",
    ])
    func oneThatNothingMakesSendableIsSkipped(source: String) throws {
        let map = try scan(source)
        #expect(map.skippedTypes.map(\.typeName) == ["Counter"])
        #expect(map.skippedTypes.map(\.reason) == [.classNotSendable])
    }

    /// Any of these may make it `Sendable`, so the check stays.
    @Test(arguments: [
        "@_Concurrency.MainActor class Counter: Equatable {}",
        "@_Store class Counter: Equatable {}",
        "final class Counter: Equatable, Sendable {}",
        "class Counter: Equatable, @unchecked Sendable {}",
        "class Counter: Equatable {}\nextension Counter: @unchecked Sendable {}",
        "#if DEBUG\nextension Counter: @unchecked Sendable {}\n#endif\nclass Counter: Equatable {}",
        "class Counter: Equatable, Error {}",
        "class Counter: Equatable, CodingKey {}",
        "class Counter: Equatable, LocalizedError {}",
        "protocol Model: Sendable {}\nclass Counter: Model, Equatable {}",
        "typealias Model = Sendable\nclass Counter: Model, Equatable {}",
        "class Base: @unchecked Sendable {}\nclass Counter: Base, Equatable {}",
        "@MainActor class Counter: Equatable {}",
        "@MainActor class Base {}\nclass Counter: Base, Equatable {}",
        "@MainActor protocol Model {}\nclass Counter: Model, Equatable {}",
        "@DatabaseActor class Counter: Equatable {}",
        "@Model class Counter: Equatable {}",
        "class Counter: UIView, Equatable {}",
        "class Counter: URLSessionDelegate, Equatable {}",
        "class Counter: Equatable { static func gen() -> Int { 0 } }",
    ])
    func oneThatMayBeSendableIsKept(source: String) throws {
        #expect(try checks(of: "Counter", in: scan(source)) == [.equatable])
    }

    /// Swift infers it for these, and an actor always is.
    @Test(arguments: ["struct", "enum", "actor"])
    func onlyAClassIsSkipped(kind: String) throws {
        #expect(try checks(of: "Counter", in: scan("\(kind) Counter: Equatable {}")) == [.equatable])
    }

    @Test func aPublicOneIsSkippedForThePublicReason() throws {
        #expect(try scan("public class Counter: Equatable {}").skippedTypes.map(\.reason) == [.notSendable])
    }

    @Test func oneThatDeclaresNothingToCheckIsNotSkipped() throws {
        let map = try scan("class Counter {}")
        #expect(map.skippedTypes.isEmpty)
        #expect(map.entries.map(\.typeName) == ["Counter"])
    }

    @Test func theReasonDoesNotSayPublic() {
        #expect(SkippedType(typeName: "Counter", reason: .classNotSendable).explanation
            == "a class without a `Sendable` conformance — the law entry points require one, "
                + "or a `gen()` in this target if the tests are in Swift 5 mode")
    }

    /// Both lists are written by hand, and a name in the wrong one costs checks.
    @Test func noNameIsInBothLists() {
        let refining = SendableNames.standardLibraryRefinements.union(SendableNames.foundationRefinements)
        #expect(SendableNames.namesWithoutSendable.isDisjoint(with: refining))
        #expect(SendableNames.namesWithoutSendable.contains("Sendable") == false)
        #expect(SendableNames.namesWithoutSendable.isSuperset(of: ["Codable", "Equatable", "NSObject"]))
    }

    /// `--advisory` told the author to add a conformance that was there.
    @Test(arguments: [
        "final class Counter: Equatable { static func == (a: Counter, b: Counter) -> Bool { true } }",
        "public struct Counter: Equatable { static func == (a: Counter, b: Counter) -> Bool { true } }",
        "struct Counter<Item>: Equatable { static func == (a: Counter, b: Counter) -> Bool { true } }",
        "private struct Counter: Equatable { static func == (a: Counter, b: Counter) -> Bool { true } }",
    ])
    func noAdviceToDeclareWhatASkippedTypeDeclares(source: String) throws {
        let map = try scan(source)
        #expect(map.skippedTypes.count == 1)
        #expect(AdvisorySuggester.suggest(from: map).isEmpty)
    }
}
