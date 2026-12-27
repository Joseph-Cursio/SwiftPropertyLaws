import Foundation
@testable import PropertyLawKit
import Testing

// MARK: - Fixtures

/// A list that values can share.
private final class SharedItems: @unchecked Sendable {
    var count = 0
}

/// Makes its storage on the first change, then shares it with every copy.
private struct LazyStorage: ValueSemantic {
    enum Mutation: CaseIterable { case add }

    private var items: SharedItems?

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.items?.count == rhs.items?.count }
    static func makeProbe() -> Self { Self() }

    static func apply(_: Mutation, to target: inout Self) {
        let used = target.items ?? SharedItems()
        used.count += 1
        target.items = used
    }
}

private final class LazyStorageObject: DefensiveCopy, @unchecked Sendable {
    enum Mutation: CaseIterable { case add }

    private var items: SharedItems?

    static func == (lhs: LazyStorageObject, rhs: LazyStorageObject) -> Bool { lhs.items?.count == rhs.items?.count }
    static func makeProbe() -> LazyStorageObject { LazyStorageObject() }

    static func apply(_: Mutation, to target: LazyStorageObject) {
        let used = target.items ?? SharedItems()
        used.count += 1
        target.items = used
    }

    func copyUnderTest() -> LazyStorageObject {
        let copy = LazyStorageObject()
        copy.items = items
        return copy
    }
}

private final class EmptiesItsSource: DefensiveCopy, @unchecked Sendable {
    enum Mutation: CaseIterable { case add }

    private var items: [Int] = []

    static func == (lhs: EmptiesItsSource, rhs: EmptiesItsSource) -> Bool { lhs.items == rhs.items }
    static func makeProbe() -> EmptiesItsSource { EmptiesItsSource() }
    static func apply(_: Mutation, to target: EmptiesItsSource) { target.items.append(1) }

    func copyUnderTest() -> EmptiesItsSource {
        let copy = EmptiesItsSource()
        swap(&copy.items, &items)
        return copy
    }
}

/// `open` makes the storage, and only `write` changes what it holds.
private struct LeaksOnceOpened: ValueSemantic {
    enum Mutation: CaseIterable { case open, write }

    private var items: SharedItems?

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.items?.count == rhs.items?.count }
    static func makeProbe() -> Self { Self() }

    static func apply(_ mutation: Mutation, to target: inout Self) {
        switch mutation {
        case .open: target.items = SharedItems()
        case .write: target.items?.count += 1
        }
    }
}

/// Shares its storage from the start. Any change but the first is made to storage of its own.
private struct SharedUntilOpened: ValueSemantic {
    enum Mutation: CaseIterable { case write }

    private var items = SharedItems()
    private var own: Int?

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.count == rhs.count }
    static func makeProbe() -> Self { Self() }

    static func apply(_: Mutation, to target: inout Self) {
        if let written = target.own {
            target.own = written + 1
        } else {
            target.items.count += 1
            target.own = target.items.count
        }
    }

    private var count: Int { own ?? items.count }
}

private final class SharedUntilOpenedObject: DefensiveCopy, @unchecked Sendable {
    enum Mutation: CaseIterable { case write }

    private var items = SharedItems()
    private var own: Int?

    private var count: Int { own ?? items.count }

    static func == (lhs: SharedUntilOpenedObject, rhs: SharedUntilOpenedObject) -> Bool { lhs.count == rhs.count }
    static func makeProbe() -> SharedUntilOpenedObject { SharedUntilOpenedObject() }

    static func apply(_: Mutation, to target: SharedUntilOpenedObject) {
        if let written = target.own {
            target.own = written + 1
        } else {
            target.items.count += 1
            target.own = target.items.count
        }
    }

    func copyUnderTest() -> SharedUntilOpenedObject {
        let copy = SharedUntilOpenedObject()
        copy.items = items
        copy.own = own
        return copy
    }
}

private final class StampsEachChange: DefensiveCopy, @unchecked Sendable {
    enum Mutation: CaseIterable { case stamp }

    private var stamps: [UUID] = []

    static func == (lhs: StampsEachChange, rhs: StampsEachChange) -> Bool { lhs.stamps == rhs.stamps }
    static func makeProbe() -> StampsEachChange { StampsEachChange() }
    static func apply(_: Mutation, to target: StampsEachChange) { target.stamps.append(UUID()) }

    func copyUnderTest() -> StampsEachChange {
        let copy = StampsEachChange()
        copy.stamps = stamps
        return copy
    }
}

private final class BecomesNaN: DefensiveCopy, @unchecked Sendable {
    enum Mutation: CaseIterable { case divideByZero }

    private var ratio = 0.0

    static func == (lhs: BecomesNaN, rhs: BecomesNaN) -> Bool { lhs.ratio == rhs.ratio }
    static func makeProbe() -> BecomesNaN { BecomesNaN() }
    static func apply(_: Mutation, to target: BecomesNaN) { target.ratio = .nan }

    func copyUnderTest() -> BecomesNaN {
        let copy = BecomesNaN()
        copy.ratio = ratio
        return copy
    }
}

/// Records an issue when it is changed more often than `limit`.
private struct CountsChanges: ValueSemantic {
    enum Mutation: CaseIterable { case add }

    @TaskLocal static var limit = Int.max

    private var count = 0

    static func makeProbe() -> Self { Self() }

    static func apply(_: Mutation, to target: inout Self) {
        target.count += 1
        if target.count > limit { Issue.record("changed \(target.count) times, with a limit of \(limit)") }
    }
}

private final class CountsChangesObject: DefensiveCopy, @unchecked Sendable {
    enum Mutation: CaseIterable { case add }

    private var counter = CountsChanges.makeProbe()

    static func == (lhs: CountsChangesObject, rhs: CountsChangesObject) -> Bool { lhs.counter == rhs.counter }
    static func makeProbe() -> CountsChangesObject { CountsChangesObject() }
    static func apply(_: Mutation, to target: CountsChangesObject) { CountsChanges.apply(.add, to: &target.counter) }

    func copyUnderTest() -> CountsChangesObject {
        let copy = CountsChangesObject()
        copy.counter = counter
        return copy
    }
}

/// The copy laws copy a fresh value and one that has been changed first (issue #193). Each leak below shows from only
/// one of the two.
///
/// Sequences have four changes or more, so a counterexample with a single one was shrunk.
struct CopyAfterChangeTests {

    private static let copyLeaks = "ValueSemantic.copyMutationDoesNotLeak"
    private static let interleavedLeaks = "ValueSemantic.copyMutationDoesNotLeakUnderInterleaving"
    private static let copyIsIndependent = "DefensiveCopy.copyIsIndependent"

    // MARK: - A leak that only a changed value has

    @Test func storageMadeByTheFirstChangeIsCaughtByBothValueLaws() async throws {
        let failures = try await failures(ofValue: LazyStorage.self)

        #expect(failures.keys.sorted() == [Self.copyLeaks, Self.interleavedLeaks])
        let leak = try #require(failures[Self.copyLeaks])
        #expect(leak.contains("applying [add] to a probe, copying it"), "\(leak)")
        #expect(leak.contains("applying [add] to the copy alone"), "\(leak)")
        let interleaved = try #require(failures[Self.interleavedLeaks])
        #expect(interleaved.contains("applying [add] to a probe first"), "\(interleaved)")
        #expect(interleaved.contains("applying [add] to a copy, then [] to the original"), "\(interleaved)")
    }

    @Test func storageMadeByTheFirstChangeIsCaughtInACopyMethod() async throws {
        let failures = try await failures(ofObject: LazyStorageObject.self)

        #expect(failures.keys.sorted() == [Self.copyIsIndependent])
        let leak = try #require(failures[Self.copyIsIndependent])
        #expect(leak.contains("applying [add] to a probe, copying it"), "\(leak)")
        #expect(leak.contains("applying [add] to the copy alone"), "\(leak)")
    }

    /// The copy takes the items away from its source. A fresh source has none to lose.
    @Test func aCopyMethodThatEmptiesItsSourceIsCaught() async throws {
        let failures = try await failures(ofObject: EmptiesItsSource.self)

        #expect(failures.keys.sorted() == [Self.copyIsIndependent])
        let leak = try #require(failures[Self.copyIsIndependent])
        #expect(leak.contains("copyUnderTest() changes its source"), "\(leak)")
        #expect(leak.contains("after applying [add] to a probe"), "\(leak)")
    }

    /// Only "open, copy, write" leaks. With two changes in all, there is one before the copy and one after, and they
    /// have to be drawn separately.
    @Test func theChangeBeforeTheCopyMayDifferFromTheOneAfterIt() async throws {
        let failures = try await failures(ofValue: LeaksOnceOpened.self, length: 2...2)

        let leak = try #require(failures[Self.copyLeaks])
        #expect(leak.contains("applying [open] to a probe, copying it"), "\(leak)")
        #expect(leak.contains("applying [write] to the copy alone"), "\(leak)")
    }

    // MARK: - A leak that only a fresh value has

    /// No sequence is empty here, so a value is never fresh unless the laws see to it.
    @Test func aLeakThatTheFirstChangeEndsIsStillCaught() async throws {
        let valueFailures = try await failures(ofValue: SharedUntilOpened.self)
        #expect(valueFailures.keys.sorted() == [Self.copyLeaks, Self.interleavedLeaks])
        let leak = try #require(valueFailures[Self.copyLeaks])
        #expect(leak.contains("after copying a probe and applying [write] to the copy alone"), "\(leak)")

        let objectFailures = try await failures(ofObject: SharedUntilOpenedObject.self)
        #expect(objectFailures.keys.sorted() == [Self.copyIsIndependent])
        let shallow = try #require(objectFailures[Self.copyIsIndependent])
        #expect(shallow.contains("after copying and applying [write] to the copy alone"), "\(shallow)")
    }

    /// The leak is in the run on a fresh value. The changes drawn for before the copy had no part in it, and with them
    /// the original doesn't change at all.
    @Test func theUnshrunkReportDescribesTheRunThatFailed() async throws {
        let violation = await #expect(throws: PropertyLawViolation.self) {
            try await checkValueSemanticPropertyLaws(
                for: SharedUntilOpened.self,
                length: 4...8,
                options: LawCheckOptions(budget: .sanity)
            )
        }
        let results = try #require(violation?.results)
        #expect(results.count == 2)
        for result in results {
            let unshrunk = try #require(result.shrunkFrom)
            #expect(!unshrunk.contains("to a probe"), "\(unshrunk)")
        }

        let shallow = await #expect(throws: PropertyLawViolation.self) {
            try await checkDefensiveCopyPropertyLaws(
                for: SharedUntilOpenedObject.self,
                length: 4...8,
                options: LawCheckOptions(budget: .sanity)
            )
        }
        let unshrunk = try #require(shallow?.results.first?.shrunkFrom)
        #expect(!unshrunk.contains("to a probe"), "\(unshrunk)")
    }

    /// The shrinker takes at most 1,000 steps, one for each change it drops.
    @Test func aLongSequenceStillShrinksToOneChange() async throws {
        let failures = try await failures(ofObject: SharedUntilOpenedObject.self, length: 600...600)
        let shallow = try #require(failures[Self.copyIsIndependent])
        #expect(shallow.contains("after copying and applying [write] to the copy alone"), "\(shallow)")
    }

    // MARK: - Correct types whose changes can't be repeated

    /// Two objects given the same changes differ, because each change makes an ID. Nothing is shared.
    @Test func aChangeThatMakesANewIDIsNotALeak() async throws {
        let failures = try await failures(ofObject: StampsEachChange.self)
        #expect(failures.isEmpty, "\(failures)")
    }

    /// After the change the object isn't equal to its twin, nor to itself.
    @Test func aChangeThatStoresNaNIsNotALeak() async throws {
        let failures = try await failures(ofObject: BecomesNaN.self)
        #expect(failures.isEmpty, "\(failures)")
    }

    // MARK: - How many changes one value gets

    /// `length` is how far the type's author said to go. This type records an issue beyond it, where a real one might
    /// overflow and end the test run.
    @Test(arguments: [0...8, 1...8, 8...8, 1...2, 1...1, 0...0])
    func noValueGetsMoreChangesThanTheLongestSequence(length: ClosedRange<Int>) async throws {
        try await CountsChanges.$limit.withValue(length.upperBound) {
            let valueFailures = try await failures(ofValue: CountsChanges.self, length: length)
            #expect(valueFailures.isEmpty, "\(valueFailures)")
            let objectFailures = try await failures(ofObject: CountsChangesObject.self, length: length)
            #expect(objectFailures.isEmpty, "\(objectFailures)")
        }
    }

    // MARK: - Running the checks

    private func failures<Value: ValueSemantic & Sendable>(
        ofValue _: Value.Type,
        length: ClosedRange<Int> = 4...8
    ) async throws -> [String: String]
    where Value.Mutation.AllCases: Sendable & RandomAccessCollection {
        try await counterexamples {
            try await checkValueSemanticPropertyLaws(
                for: Value.self,
                length: length,
                options: LawCheckOptions(budget: .sanity)
            )
        }
    }

    private func failures<Value: DefensiveCopy & Sendable>(
        ofObject _: Value.Type,
        length: ClosedRange<Int> = 4...8
    ) async throws -> [String: String]
    where Value.Mutation.AllCases: Sendable & RandomAccessCollection {
        try await counterexamples {
            try await checkDefensiveCopyPropertyLaws(
                for: Value.self,
                length: length,
                options: LawCheckOptions(budget: .sanity)
            )
        }
    }

    /// The counterexample of each law that failed, by the law's name.
    private func counterexamples(
        _ check: () async throws -> [CheckResult]
    ) async throws -> [String: String] {
        let results: [CheckResult]
        do {
            results = try await check()
        } catch let violation as PropertyLawViolation {
            results = violation.results
        }
        var found: [String: String] = [:]
        for result in results {
            if case .failed(let counterexample) = result.outcome {
                found[result.protocolLaw] = counterexample
            }
        }
        return found
    }
}
