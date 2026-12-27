import Foundation
@testable import PropertyLawKit
import Testing

// MARK: - Correct types whose changes can't be repeated

/// Two notes given the same change differ, because each change makes an ID. Nothing is shared.
private struct StampedNote: ValueSemantic {
    enum Mutation: CaseIterable { case stamp }

    private var stamps: [UUID] = []

    static func makeProbe() -> Self { Self() }
    static func apply(_: Mutation, to target: inout Self) { target.stamps.append(UUID()) }
}

/// After the change a reading isn't equal to its twin, nor to itself.
private struct Reading: ValueSemantic {
    enum Mutation: CaseIterable { case divideByZero, set }

    private var ratio = 0.0

    static func makeProbe() -> Self { Self() }

    static func apply(_ mutation: Mutation, to target: inout Self) {
        switch mutation {
        case .divideByZero: target.ratio = .nan

        case .set: target.ratio = 1
        }
    }
}

/// Two coins given the same change are equal half the time.
private struct Coin: ValueSemantic {
    enum Mutation: CaseIterable { case toss }

    private var isHeads = false

    static func makeProbe() -> Self { Self() }
    static func apply(_: Mutation, to target: inout Self) { target.isHeads = Bool.random() }
}

/// Two rolls are equal once in a hundred times.
private struct Roll: ValueSemantic {
    enum Mutation: CaseIterable { case roll }

    private var number = 0

    static func makeProbe() -> Self { Self() }
    static func apply(_: Mutation, to target: inout Self) { target.number = Int.random(in: 1...100) }
}

/// Two changes differ about once in fifty times.
private struct RareSpark: ValueSemantic {
    enum Mutation: CaseIterable { case strike }

    private var isLit = false

    static func makeProbe() -> Self { Self() }
    static func apply(_: Mutation, to target: inout Self) { target.isLit = Int.random(in: 1...100) == 1 }
}

/// Two changes made at once often store the same time.
private struct TouchedFile: ValueSemantic {
    enum Mutation: CaseIterable { case touch }

    private var touched: Date?

    static func makeProbe() -> Self { Self() }
    static func apply(_: Mutation, to target: inout Self) { target.touched = Date() }
}

/// Equal sets hold their elements in different orders, and `list` stores the order.
private struct ListedSet: ValueSemantic {
    enum Mutation: CaseIterable { case insert, list }

    private var numbers: Set<Int> = []
    private var listed: [Int] = []

    static func makeProbe() -> Self { Self() }

    static func apply(_ mutation: Mutation, to target: inout Self) {
        switch mutation {
        case .insert: target.numbers.insert(target.numbers.count % 6)

        case .list: target.listed = Array(target.numbers)
        }
    }
}

/// Each change takes the next of four colors, which all values draw from.
private struct Swatch: ValueSemantic {
    enum Mutation: CaseIterable { case recolor }

    private final class Palette: @unchecked Sendable { var used = 0 }

    private static let palette = Palette()

    private var color = 0

    static func makeProbe() -> Self { Self() }

    static func apply(_: Mutation, to target: inout Self) {
        palette.used += 1
        target.color = palette.used % 4
    }
}

/// `sign` can be repeated until the note is open.
private struct OpenNote: ValueSemantic {
    enum Mutation: CaseIterable { case open, sign, write }

    private var isOpen = false
    private var signature: UUID?
    private var lines = 0

    static func makeProbe() -> Self { Self() }

    static func apply(_ mutation: Mutation, to target: inout Self) {
        switch mutation {
        case .open: target.isOpen = true

        case .sign: if target.isOpen { target.signature = UUID() }

        case .write: target.lines += 1
        }
    }
}

/// The interleaving law gives the original and its twin the same changes and compares them. That says nothing about a
/// copy when equal values come out of a change unequal, and correct types were reported.
struct UnrepeatableChangeTests {

    @Test(arguments: [1...1, 0...16, 4...8])
    func aChangeThatMakesANewIDIsNotALeak(length: ClosedRange<Int>) async throws {
        let failures = try await failures(of: StampedNote.self, length: length)
        #expect(failures.isEmpty, "\(failures)")
    }

    @Test func aChangeThatStoresNaNIsNotALeak() async throws {
        let failures = try await failures(of: Reading.self)
        #expect(failures.isEmpty, "\(failures)")
    }

    /// Random changes, from often equal to seldom equal. The twins can be equal by chance after the changes made before
    /// the copy, and then differ after the next.
    @Test func aRandomChangeIsNotALeak() async throws {
        let options = LawCheckOptions(budget: .standard)
        let coin = try await failures(of: Coin.self, length: 0...16, options: options)
        #expect(coin.isEmpty, "\(coin)")
        let roll = try await failures(of: Roll.self, length: 0...16, options: options)
        #expect(roll.isEmpty, "\(roll)")
        let spark = try await failures(of: RareSpark.self, length: 0...16, options: options)
        #expect(spark.isEmpty, "\(spark)")
    }

    @Test func aChangeThatStoresTheTimeIsNotALeak() async throws {
        let options = LawCheckOptions(budget: .standard)
        let failures = try await failures(of: TouchedFile.self, length: 0...16, options: options)
        #expect(failures.isEmpty, "\(failures)")
    }

    @Test func aChangeThatStoresTheOrderOfASetIsNotALeak() async throws {
        let options = LawCheckOptions(budget: .standard)
        let failures = try await failures(of: ListedSet.self, length: 0...16, options: options)
        #expect(failures.isEmpty, "\(failures)")
    }

    /// The original and its twin always get different colors. Replays made one after the other could all get the same.
    @Test func aChangeThatTakesTheNextOfAFewValuesIsNotALeak() async throws {
        let failures = try await failures(of: Swatch.self)
        #expect(failures.isEmpty, "\(failures)")
    }

    /// Whether `sign` can be repeated depends on the changes before the copy.
    @Test func aChangeThatOnlySomeStatesMakeUnrepeatableIsNotALeak() async throws {
        let failures = try await failures(of: OpenNote.self)
        #expect(failures.isEmpty, "\(failures)")
    }

    /// The first `sign` does nothing, so it stays. The second makes an ID.
    @Test func onlyTheChangesThatCannotBeRepeatedAreLeftOut() {
        let run = CopyRun<OpenNote.Mutation>(
            beforeCopy: [.write],
            toCopy: [.write],
            toOriginal: [.sign, .open, .sign, .write]
        )
        let rest = withoutUnrepeatableChanges(run, makeProbe: OpenNote.makeProbe, apply: OpenNote.apply)
        #expect(rest.beforeCopy == [.write])
        #expect(rest.toCopy == [.write])
        #expect(rest.toOriginal == [.sign, .open, .write])
    }

    private func failures<Value: ValueSemantic & Sendable>(
        of _: Value.Type,
        length: ClosedRange<Int> = 4...8,
        options: LawCheckOptions = LawCheckOptions(budget: .sanity)
    ) async throws -> [String: String]
    where Value.Mutation.AllCases: Sendable & RandomAccessCollection {
        try await counterexamples {
            try await checkValueSemanticPropertyLaws(for: Value.self, length: length, options: options)
        }
    }
}
