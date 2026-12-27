import Foundation
@testable import PropertyLawKit
import Testing

/// Loses everything that was added.
private final class EmptyCopy: DefensiveCopy, @unchecked Sendable {
    enum Mutation: CaseIterable { case add }

    private var items: [Int] = []

    static func == (lhs: EmptyCopy, rhs: EmptyCopy) -> Bool { lhs.items == rhs.items }
    static func makeProbe() -> EmptyCopy { EmptyCopy() }
    static func apply(_: Mutation, to target: EmptyCopy) { target.items.append(1) }

    func copyUnderTest() -> EmptyCopy { EmptyCopy() }
}

/// Copies its items, and forgets whether it is locked.
private final class ForgetsTheLock: DefensiveCopy, @unchecked Sendable {
    enum Mutation: CaseIterable { case add, lock }

    private var items: [Int] = []
    private var isLocked = false

    static func == (lhs: ForgetsTheLock, rhs: ForgetsTheLock) -> Bool {
        lhs.items == rhs.items && lhs.isLocked == rhs.isLocked
    }

    static func makeProbe() -> ForgetsTheLock { ForgetsTheLock() }

    static func apply(_ mutation: Mutation, to target: ForgetsTheLock) {
        switch mutation {
        case .add: target.items.append(1)
        case .lock: target.isLocked = true
        }
    }

    func copyUnderTest() -> ForgetsTheLock {
        let copy = ForgetsTheLock()
        copy.items = items
        return copy
    }
}

/// Loses the title it was made with. Any change gives it one that is copied.
private final class LosesItsFirstTitle: DefensiveCopy, @unchecked Sendable {
    enum Mutation: CaseIterable { case rename }

    private var given: String?

    private var title: String

    init(title: String) { self.title = title }

    static func == (lhs: LosesItsFirstTitle, rhs: LosesItsFirstTitle) -> Bool {
        (lhs.given ?? lhs.title) == (rhs.given ?? rhs.title)
    }

    static func makeProbe() -> LosesItsFirstTitle { LosesItsFirstTitle(title: "Mix") }
    static func apply(_: Mutation, to target: LosesItsFirstTitle) { target.given = "Summer" }

    func copyUnderTest() -> LosesItsFirstTitle {
        let copy = LosesItsFirstTitle(title: "")
        copy.given = given
        return copy
    }
}

/// Correct. Its copy holds the same numbers in another array, and two arrays that hold a NaN are equal only if they
/// share their storage.
private final class ListOfNaN: DefensiveCopy, @unchecked Sendable {
    enum Mutation: CaseIterable { case addNaN }

    private var ratios: [Double] = []

    static func == (lhs: ListOfNaN, rhs: ListOfNaN) -> Bool { lhs.ratios == rhs.ratios }
    static func makeProbe() -> ListOfNaN { ListOfNaN() }
    static func apply(_: Mutation, to target: ListOfNaN) { target.ratios.append(.nan) }

    func copyUnderTest() -> ListOfNaN {
        let copy = ListOfNaN()
        for ratio in ratios { copy.ratios.append(ratio) }
        return copy
    }
}

/// Correct, as `ListOfNaN` is. Two of these are equal while they share the array they were given.
private final class SharedListOfNaN: DefensiveCopy, @unchecked Sendable {
    enum Mutation: CaseIterable { case clear }

    private static let missing: [Double] = [.nan, .nan]

    private var ratios: [Double] = []

    static func == (lhs: SharedListOfNaN, rhs: SharedListOfNaN) -> Bool { lhs.ratios == rhs.ratios }
    static func makeProbe() -> SharedListOfNaN { SharedListOfNaN() }
    static func apply(_: Mutation, to target: SharedListOfNaN) { target.ratios = missing }

    func copyUnderTest() -> SharedListOfNaN {
        let copy = SharedListOfNaN()
        for ratio in ratios { copy.ratios.append(ratio) }
        return copy
    }
}

/// Loses everything, and no two objects given the same changes are equal.
private final class LosesNewIDs: DefensiveCopy, @unchecked Sendable {
    enum Mutation: CaseIterable { case add }

    private var ids: [UUID] = []

    static func == (lhs: LosesNewIDs, rhs: LosesNewIDs) -> Bool { lhs.ids == rhs.ids }
    static func makeProbe() -> LosesNewIDs { LosesNewIDs() }
    static func apply(_: Mutation, to target: LosesNewIDs) { target.ids.append(UUID()) }

    func copyUnderTest() -> LosesNewIDs { LosesNewIDs() }
}

/// Gives each copy an ID of its own, although `==` compares it.
private final class CopyGetsANewID: DefensiveCopy, @unchecked Sendable {
    enum Mutation: CaseIterable { case add }

    private var id = 0
    private var stamp: UUID?

    static func == (lhs: CopyGetsANewID, rhs: CopyGetsANewID) -> Bool { lhs.id == rhs.id && lhs.stamp == rhs.stamp }
    static func makeProbe() -> CopyGetsANewID { CopyGetsANewID() }
    static func apply(_: Mutation, to target: CopyGetsANewID) { target.id += 1 }

    func copyUnderTest() -> CopyGetsANewID {
        let copy = CopyGetsANewID()
        copy.id = id
        copy.stamp = UUID()
        return copy
    }
}

/// Moves its items to the copy.
private final class MovesItsItems: DefensiveCopy, @unchecked Sendable {
    enum Mutation: CaseIterable { case add }

    private var items: [Int] = []

    static func == (lhs: MovesItsItems, rhs: MovesItsItems) -> Bool { lhs.items == rhs.items }
    static func makeProbe() -> MovesItsItems { MovesItsItems() }
    static func apply(_: Mutation, to target: MovesItsItems) { target.items.append(1) }

    func copyUnderTest() -> MovesItsItems {
        let copy = MovesItsItems()
        swap(&copy.items, &items)
        return copy
    }
}

/// Makes one bad copy, the first time it copies an object that has been changed.
private final class FailsOnce: DefensiveCopy, @unchecked Sendable {
    enum Mutation: CaseIterable { case add }

    final class Fault: @unchecked Sendable {
        private let lock = NSLock()
        private var isDue = true

        func occurs() -> Bool {
            lock.withLock {
                defer { isDue = false }
                return isDue
            }
        }
    }

    @TaskLocal static var fault = Fault()

    private var total = 0

    static func == (lhs: FailsOnce, rhs: FailsOnce) -> Bool { lhs.total == rhs.total }
    static func makeProbe() -> FailsOnce { FailsOnce() }
    static func apply(_: Mutation, to target: FailsOnce) { target.total += 1 }

    func copyUnderTest() -> FailsOnce {
        let copy = FailsOnce()
        copy.total = total > 0 && Self.fault.occurs() ? 0 : total
        return copy
    }
}

/// Loses everything, and what it loses isn't equal to itself.
private final class LosesNaN: DefensiveCopy, @unchecked Sendable {
    enum Mutation: CaseIterable { case addNaN }

    private var ratios: [Double] = []

    static func == (lhs: LosesNaN, rhs: LosesNaN) -> Bool { lhs.ratios == rhs.ratios }
    static func makeProbe() -> LosesNaN { LosesNaN() }
    static func apply(_: Mutation, to target: LosesNaN) { target.ratios.append(.nan) }

    func copyUnderTest() -> LosesNaN { LosesNaN() }
}

/// Copies everything. No two probes are equal, which is a fault of `makeProbe()` and not of the copy.
private final class HasItsOwnID: DefensiveCopy, @unchecked Sendable {
    enum Mutation: CaseIterable { case add }

    private var id = UUID()
    private var items: [Int] = []

    static func == (lhs: HasItsOwnID, rhs: HasItsOwnID) -> Bool { lhs.id == rhs.id && lhs.items == rhs.items }
    static func makeProbe() -> HasItsOwnID { HasItsOwnID() }
    static func apply(_: Mutation, to target: HasItsOwnID) { target.items.append(1) }

    func copyUnderTest() -> HasItsOwnID {
        let copy = HasItsOwnID()
        copy.id = id
        copy.items = items
        return copy
    }
}

/// `DefensiveCopy.copyEqualsSource`: a copy that lost something is reported (issue #194).
///
/// Sequences have four changes or more, so a counterexample with fewer was shrunk.
struct CopyEqualsSourceTests {

    private static let law = "DefensiveCopy.copyEqualsSource"

    @Test func anEmptyCopyIsReported() async throws {
        let failures = try await failures(of: EmptyCopy.self)
        #expect(Array(failures.keys) == [Self.law])
        let lost = try #require(failures[Self.law])
        #expect(lost.contains("after applying [add] to a probe, its copy isn't equal to it"), "\(lost)")
    }

    @Test func aCopyThatLosesOnePropertyIsReported() async throws {
        let failures = try await failures(of: ForgetsTheLock.self)
        #expect(Array(failures.keys) == [Self.law])
        let lost = try #require(failures[Self.law])
        #expect(lost.contains("after applying [lock] to a probe, its copy isn't equal to it"), "\(lost)")
    }

    /// No sequence is empty here, so a fresh object is never copied unless the law sees to it.
    @Test func aCopyThatLosesWhatAFreshObjectHoldsIsReported() async throws {
        let failures = try await failures(of: LosesItsFirstTitle.self)
        #expect(Array(failures.keys) == [Self.law])
        let lost = try #require(failures[Self.law])
        #expect(lost.contains("the copy of a fresh probe isn't equal to it"), "\(lost)")
    }

    @Test func aCopiedListOfNaNIsNotReported() async throws {
        let failures = try await failures(of: ListOfNaN.self)
        #expect(failures.isEmpty, "\(failures)")
    }

    /// The two lists differ although nothing was lost, and two objects with the same changes are equal here.
    @Test func aCopyOfASharedListOfNaNIsNotReported() async throws {
        let failures = try await failures(of: SharedListOfNaN.self)
        #expect(failures.isEmpty, "\(failures)")
    }

    @Test func aLossIsReportedAlthoughTheChangesCannotBeRepeated() async throws {
        let failures = try await failures(of: LosesNewIDs.self)
        #expect(Array(failures.keys) == [Self.law])
        let lost = try #require(failures[Self.law])
        #expect(lost.contains("after applying [add] to a probe, its copy isn't equal to it"), "\(lost)")
    }

    /// A NaN excuses a copy only if two copies differ from each other. These are both empty.
    @Test func anEmptyCopyOfAListOfNaNIsReported() async throws {
        let failures = try await failures(of: LosesNaN.self)
        #expect(Array(failures.keys) == [Self.law])
    }

    /// No two copies are equal here either, as with a NaN.
    @Test func aCopyWithANewIDIsReported() async throws {
        let failures = try await failures(of: CopyGetsANewID.self)
        #expect(Array(failures.keys) == [Self.law])
    }

    @Test func aFaithfulCopyIsNotBlamedForUnequalProbes() async throws {
        let failures = try await failures(of: HasItsOwnID.self)
        #expect(failures[Self.law] == nil, "\(failures)")
    }

    /// One of these fails only when it is fresh, the other only when it has been changed.
    @Test func theUnshrunkReportDescribesTheRunThatFailed() async throws {
        let fresh = try #require(try await unshrunkReport(of: LosesItsFirstTitle.self))
        #expect(fresh.contains("the copy of a fresh probe"), "\(fresh)")
        let changed = try #require(try await unshrunkReport(of: EmptyCopy.self))
        #expect(changed.contains("after applying [add, add, add, add"), "\(changed)")
    }

    /// With one change at most, `copyIsIndependent` only copies fresh objects, and those have nothing to lose.
    @Test func aCopyMethodThatEmptiesItsSourceIsReportedAsThat() async throws {
        let failures = try await failures(of: MovesItsItems.self, length: 1...1)
        #expect(Array(failures.keys) == [Self.law])
        let moved = try #require(failures[Self.law])
        #expect(moved.contains("changes its source: after applying [add] to a probe"), "\(moved)")
        #expect(!moved.contains("doesn't keep the value"), "\(moved)")
    }

    @Test func aFailureThatDoesNotRepeatIsReportedAsThat() async throws {
        let failures = try await FailsOnce.$fault.withValue(FailsOnce.Fault()) {
            try await counterexamples {
                try await checkDefensiveCopyPropertyLaws(
                    for: FailsOnce.self,
                    length: 2...2,
                    options: LawCheckOptions(
                        budget: .sanity,
                        suppressions: [
                            .skip(.defensiveCopy(.copyIsDistinctInstance), reason: "it copies too"),
                            .skip(.defensiveCopy(.copyIsIndependent), reason: "it copies too"),
                        ]
                    )
                )
            }
        }
        let once = try #require(failures[Self.law])
        #expect(once.contains("doesn't always keep the value"), "\(once)")
        #expect(once.contains("[] or [add, add]"), "\(once)")
    }

    @Test func theLawCanBeSuppressedByName() async throws {
        let options = LawCheckOptions(
            budget: .sanity,
            suppressions: [.skip(.defensiveCopy(.copyEqualsSource), reason: "the copy starts empty on purpose")]
        )
        let results = try await checkDefensiveCopyPropertyLaws(for: EmptyCopy.self, options: options)
        #expect(results.map(\.protocolLaw).contains(Self.law))
    }

    private func unshrunkReport<Value: DefensiveCopy & Sendable>(of _: Value.Type) async throws -> String?
    where Value.Mutation.AllCases: Sendable & RandomAccessCollection {
        let violation = await #expect(throws: PropertyLawViolation.self) {
            try await checkDefensiveCopyPropertyLaws(
                for: Value.self,
                length: 4...8,
                options: LawCheckOptions(budget: .sanity)
            )
        }
        return violation?.results.first { result in result.protocolLaw == Self.law }?.shrunkFrom
    }

    /// The counterexample of each law that failed, by the law's name.
    private func failures<Value: DefensiveCopy & Sendable>(
        of _: Value.Type,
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
}
