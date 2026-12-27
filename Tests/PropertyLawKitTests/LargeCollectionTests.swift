import PropertyBased
@testable import PropertyLawKit
import Testing

/// Reads 0, 1, 2, ... by iterator, and something else at the last index.
private struct WrongLastSubscript: Collection, Sendable {
    let count: Int

    var startIndex: Int { 0 }
    var endIndex: Int { count }

    subscript(position: Int) -> Int { position == count - 1 ? -1 : position }

    func index(after index: Int) -> Int { index + 1 }
    func makeIterator() -> Range<Int>.Iterator { (0 ..< count).makeIterator() }
}

/// The iterator gives one element more than there are indices.
private struct OneElementTooMany: Collection, Sendable {
    let count: Int

    var startIndex: Int { 0 }
    var endIndex: Int { count }

    subscript(position: Int) -> Int { position }

    func index(after index: Int) -> Int { index + 1 }
    func makeIterator() -> ClosedRange<Int>.Iterator { (0 ... count).makeIterator() }
}

/// Each iterator gives another last element than the one before it.
private final class ChangingLastElement: Collection, @unchecked Sendable {
    let count: Int
    private var iteratorsMade = 0

    var startIndex: Int { 0 }
    var endIndex: Int { count }

    init(count: Int) { self.count = count }

    subscript(position: Int) -> Int { position }

    func index(after index: Int) -> Int { index + 1 }

    func makeIterator() -> AnyIterator<Int> {
        iteratorsMade += 1
        let last = -iteratorsMade
        var numbers = (0 ..< count).makeIterator()
        return AnyIterator { [count] in
            numbers.next().map { $0 == count - 1 ? last : $0 }
        }
    }
}

/// Has its own `count`, since the default one walks the indices and would never return.
private struct StuckIndex: Collection, Sendable {
    var startIndex: Int { 0 }
    var endIndex: Int { 3 }
    var count: Int { 3 }

    subscript(position: Int) -> Int { position }

    func index(after index: Int) -> Int { index }
}

/// Has ten elements, and says that it has none.
private struct DeniesItsElements: Collection, Sendable {
    var startIndex: Int { 0 }
    var endIndex: Int { 10 }
    var count: Int { 0 }

    subscript(position: Int) -> Int { position }

    func index(after index: Int) -> Int { index + 1 }
}

/// All iterators read from one cursor, so a second one finds nothing left. Only `count` goes back to the start.
private final class SharedCursor: Collection, @unchecked Sendable {
    private var position = 0

    var startIndex: Int { 0 }
    var endIndex: Int { 5 }

    var count: Int {
        position = 0
        return 5
    }

    subscript(position: Int) -> Int { position }

    func index(after index: Int) -> Int { index + 1 }

    func makeIterator() -> AnyIterator<Int> {
        AnyIterator {
            guard self.position < 5 else { return nil }
            defer { self.position += 1 }
            return self.position
        }
    }
}

/// The collection laws read a large collection to its end.
///
/// They stopped reading at 100,000 elements, so `indexValidity` reported a
/// correct collection with more, and `nonMutation` never saw the rest of it.
@Suite struct LargeCollectionTests {

    private static let size = 100_001

    private func failedLaws<C: Collection & Sendable>(_ sample: C) async throws -> [String]
    where C.Element: Equatable & Sendable {
        var results: [CheckResult] = []
        _ = try await recordedWarnings {
            do {
                results = try await checkCollectionPropertyLaws(
                    using: Gen.always(sample),
                    options: LawCheckOptions(budget: .custom(trials: 1)),
                    laws: .ownOnly
                )
            } catch let violation as PropertyLawViolation {
                results = violation.allResults
            }
        }
        #expect(results.count == 3)
        return results.filter(\.isViolation).map(\.protocolLaw)
    }

    @Test(arguments: [99_999, 100_000, 100_001, 100_002, 150_000])
    func aCorrectCollectionPassesAtAnySize(_ size: Int) async throws {
        #expect(try await failedLaws(0 ..< size).isEmpty)
    }

    /// Passing a large collection must not come from comparing less of it.
    @Test func aWrongLastElementIsReported() async throws {
        let failed = try await failedLaws(WrongLastSubscript(count: Self.size))
        #expect(failed == ["Collection.indexValidity"])
    }

    /// The laws read one element more than `count`, or they would miss this.
    @Test func anElementPastTheCountIsReported() async throws {
        let failed = try await failedLaws(OneElementTooMany(count: Self.size))
        #expect(failed == ["Collection.countConsistency", "Collection.indexValidity"])
    }

    @Test func aLastElementThatChangesIsReported() async throws {
        let failed = try await failedLaws(ChangingLastElement(count: Self.size))
        #expect(failed.contains("Collection.nonMutation"), "got \(failed)")
    }

    /// Only its `count` is wrong. Read no further than that, its indices would seem wrong too.
    @Test func aCountThatIsTooLowIsNotBlamedOnTheIndices() async throws {
        let failed = try await failedLaws(DeniesItsElements())
        #expect(failed == ["Collection.countConsistency"])
    }

    /// Asking a small collection for its `count` before reading it would hide this.
    @Test func aCountThatRewindsTheIteratorsHidesNothing() async throws {
        let failed = try await failedLaws(SharedCursor())
        #expect(failed == ["Collection.indexValidity"])
    }

    /// The limit is still there for a walk that never ends. The iterator here
    /// is the default one, so it never ends either.
    @Test func anIndexThatNeverAdvancesIsReported() async throws {
        let failed = try await failedLaws(StuckIndex())
        #expect(failed == ["Collection.countConsistency", "Collection.indexValidity"])
    }
}
