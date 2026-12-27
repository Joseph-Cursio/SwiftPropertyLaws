import PropertyBased
@testable import PropertyLawKit
import Testing

/// Text whose methods go wrong only where characters join.
private struct FaultyText<Fault: JoinFault>: RangeReplaceableCollection {
    private(set) var text: String

    init() { text = "" }
    init(text: String) { self.text = text }

    var startIndex: String.Index { text.startIndex }
    var endIndex: String.Index { text.endIndex }

    func index(after index: String.Index) -> String.Index { text.index(after: index) }

    subscript(position: String.Index) -> Character { text[position] }

    mutating func replaceSubrange(_ range: Range<String.Index>, with others: some Collection<Character>) {
        text.replaceSubrange(range, with: others)
    }

    mutating func remove(at index: String.Index) -> Character {
        let before = text
        let position = text.distance(from: text.startIndex, to: index)
        let removed = text.remove(at: index)
        guard text.count < before.count - 1 else { return removed }
        return Fault.afterRemoving(removed, at: position, from: before, leaving: &text)
    }

    mutating func insert(_ character: Character, at index: String.Index) {
        text.insert(character, at: Fault.place(of: index, in: text))
    }
}

private protocol JoinFault: Sendable {
    static func afterRemoving(_ removed: Character, at position: Int, from before: String, leaving text: inout String)
        -> Character
    static func place(of index: String.Index, in text: String) -> String.Index
}

/// Nothing is wrong.
private enum NoFault: JoinFault {}

/// The joined character is lost.
private enum LosesTheJoinedCharacter: JoinFault {
    static func afterRemoving(_ removed: Character, at position: Int, from _: String, leaving text: inout String)
        -> Character {
        text.remove(at: text.index(text.startIndex, offsetBy: position - 1))
        return removed
    }
}

/// The character before the removed one is returned.
private enum ReturnsTheWrongCharacter: JoinFault {
    static func afterRemoving(_: Character, at position: Int, from before: String, leaving _: inout String)
        -> Character {
        before[before.index(before.startIndex, offsetBy: position - 1)]
    }
}

/// An insert into text that holds "\r\n" goes to the front. Text made one character at a time goes wrong with it.
private enum InsertsAtTheFront: JoinFault {
    static func place(of index: String.Index, in text: String) -> String.Index {
        text.contains("\r\n") ? text.startIndex : index
    }
}

/// Numbers that follow a rule after every change, though a list may be made that doesn't.
private struct RuledList<Rule: ListRule>: RangeReplaceableCollection {
    private(set) var numbers: [Int]

    init() { numbers = [] }
    init(holding numbers: [Int]) { self.numbers = numbers }

    var startIndex: Int { 0 }
    var endIndex: Int { numbers.count }

    func index(after index: Int) -> Int { index + 1 }

    subscript(position: Int) -> Int { numbers[position] }

    mutating func replaceSubrange(_ range: Range<Int>, with others: some Collection<Int>) {
        numbers.replaceSubrange(range, with: others)
        numbers = Rule.applied(to: numbers)
    }
}

private protocol ListRule: Sendable {
    static func applied(to numbers: [Int]) -> [Int]
}

private enum Ascending: ListRule {
    static func applied(to numbers: [Int]) -> [Int] { numbers.sorted() }
}

/// The smallest number is moved to the front, as a heap does.
private enum SmallestFirst: ListRule {
    static func applied(to numbers: [Int]) -> [Int] {
        var numbers = numbers
        if let smallest = numbers.indices.min(by: { numbers[$0] < numbers[$1] }) { numbers.swapAt(0, smallest) }
        return numbers
    }
}

private enum NoZeroAtTheFront: ListRule {
    static func applied(to numbers: [Int]) -> [Int] { Array(numbers.drop { $0 == 0 }) }
}

private enum NoZeroAtTheEnd: ListRule {
    static func applied(to numbers: [Int]) -> [Int] { Array(numbers.reversed().drop { $0 == 0 }.reversed()) }
}

/// A number and its opposite cancel out where they meet, as steps to the left and to the right do.
private enum OppositesCancel: ListRule {
    static func applied(to numbers: [Int]) -> [Int] {
        numbers.reduce(into: []) { kept, number in
            if kept.last == -number { kept.removeLast() } else { kept.append(number) }
        }
    }
}

/// A queue whose `remove(at:)` takes out everything up to the position as well.
private struct ImpatientQueue: RangeReplaceableCollection {
    private(set) var names: [String]

    init() { names = [] }
    init(waiting names: [String]) { self.names = names }

    var startIndex: Int { 0 }
    var endIndex: Int { names.count }

    func index(after index: Int) -> Int { index + 1 }

    subscript(position: Int) -> String { names[position] }

    mutating func replaceSubrange(_ range: Range<Int>, with others: some Collection<String>) {
        names.replaceSubrange(range, with: others)
    }

    mutating func remove(at index: Int) -> String {
        let removed = names[index]
        names.removeSubrange(0...index)
        return removed
    }
}

/// In some collections, elements that come to stand next to each other join into one. `String` is one: a return and a
/// line feed are one character. Putting an element back between them doesn't take them apart again, and that isn't a
/// fault of `remove(at:)` or `insert(_:at:)`.
struct JoiningElementsTests {

    private static let roundTrip = "RangeReplaceableCollection.removeAtInsertRoundTrip"

    private func failures<Value: RangeReplaceableCollection & Sendable>(
        on sample: Value
    ) async throws -> [String: String] where Value.Element: Equatable & Sendable {
        try await failures(drawing: Gen<Value>.always(sample))
    }

    private func failures<Value: RangeReplaceableCollection & Sendable>(
        drawing generator: Generator<Value, some SendableSequenceType>,
        budget: TrialBudget = .sanity
    ) async throws -> [String: String] where Value.Element: Equatable & Sendable {
        do {
            try await checkRangeReplaceableCollectionPropertyLaws(
                using: generator,
                options: LawCheckOptions(budget: budget),
                laws: .ownOnly
            )
        } catch let violation as PropertyLawViolation {
            return Dictionary(uniqueKeysWithValues: violation.results.compactMap { result in
                guard case .failed(let counterexample) = result.outcome else { return nil }
                return (result.protocolLaw, counterexample)
            })
        }
        return [:]
    }

    // MARK: - Correct types

    @Test(arguments: [
        "\ra\n",
        "e\n\u{301}",
        "👩\u{200D}-👧",
        "ᄀ-ᅡ",
    ])
    func charactersMayJoin(text: String) async throws {
        #expect(Array(text).count == 3)
        #expect(try await failures(on: text).isEmpty)
        #expect(try await failures(on: text[...]).isEmpty)
        #expect(try await failures(on: FaultyText<NoFault>(text: text)).isEmpty)
    }

    /// Without the hyphen the letters pair up from the first one on. That makes three other flags, the last of them
    /// half a flag, so the count falls by one as it does when nothing joins.
    @Test func flagsMayPairUpAnew() async throws {
        let text = "🇦-🇧🇨🇩🇪"
        #expect(Array(text).count == 4)
        #expect(Array(text.filter { $0 != "-" }) == ["🇦🇧", "🇨🇩", "🇪"])
        #expect(try await failures(on: text).isEmpty)
    }

    @Test func textOfScalarsThatJoinPasses() async throws {
        let scalars: [Unicode.Scalar] = [
            "\r", "\n", "a", "e", "\u{301}", "\u{200D}", "👩", "👧", "🇦", "🇧", "ᄀ", "ᅡ", "ᆨ", "क", "\u{94D}", "ष",
        ]
        let text = Gen<Int>.int(in: 0..<scalars.count).array(of: 0...8).map { indices in
            var text = ""
            text.unicodeScalars.append(contentsOf: indices.map { scalars[$0] })
            return text
        }
        #expect(try await failures(drawing: text, budget: .standard).isEmpty)
    }

    /// Without the 2 nothing is left, so there is no place to put it back.
    @Test func elementsMayCancelOut() async throws {
        #expect(try await failures(on: RuledList<OppositesCancel>(holding: [1, 2, -1])).isEmpty)
        #expect(try await failures(on: RuledList<OppositesCancel>(holding: [3, 1, 2, -1, 4])).isEmpty)
    }

    // MARK: - Faults that must still be found

    /// The second text leaves enough to put the "a" back at the same position.
    @Test(arguments: ["\ra\n", "\ra\nb"])
    func aCharacterLostWhereOthersJoinIsReported(text: String) async throws {
        let failures = try await failures(on: FaultyText<LosesTheJoinedCharacter>(text: text))
        #expect(failures.keys.sorted() == [Self.roundTrip])
    }

    @Test func theWrongCharacterReturnedWhereOthersJoinIsReported() async throws {
        let failures = try await failures(on: FaultyText<ReturnsTheWrongCharacter>(text: "\ra\n"))
        #expect(failures.keys.sorted() == [Self.roundTrip])
    }

    @Test func anInsertInTheWrongPlaceWhereOthersJoinIsReported() async throws {
        let failures = try await failures(on: FaultyText<InsertsAtTheFront>(text: "\ra\n"))
        #expect(failures.keys.sorted() == [Self.roundTrip])
    }

    /// Every new list agrees with these, because all of them follow the rule. Nothing joins, though: the numbers on one
    /// side of the removed one already change by themselves.
    @Test func aListThatRearrangesOrDropsItsElementsIsReported() async throws {
        #expect(try await failures(on: RuledList<Ascending>(holding: [2, 1])).keys.contains(Self.roundTrip))
        #expect(try await failures(on: RuledList<SmallestFirst>(holding: [1, 3, 2])).keys.contains(Self.roundTrip))
        #expect(try await failures(on: RuledList<NoZeroAtTheFront>(holding: [4, 0, 2])).keys.contains(Self.roundTrip))
        #expect(try await failures(on: RuledList<NoZeroAtTheEnd>(holding: [4, 0, 2])).keys.contains(Self.roundTrip))
    }

    /// Too little is left to insert at the same position. The law went on, and the insert stopped the test run.
    @Test func aRemovalThatLeavesTooLittleIsReported() async throws {
        let failures = try await failures(on: ImpatientQueue(waiting: ["Ana", "Ben"]))
        let message = try #require(failures[Self.roundTrip])
        #expect(message == #"remove(at: pos 1) on ["Ana", "Ben"]… left []…, so there is no pos 1 to insert at"#)
    }
}

extension JoinFault {
    static func afterRemoving(_ removed: Character, at _: Int, from _: String, leaving _: inout String) -> Character {
        removed
    }
    static func place(of index: String.Index, in _: String) -> String.Index { index }
}
