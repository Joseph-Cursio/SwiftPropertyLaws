import Foundation
import PropertyBased
@testable import PropertyLawKit
import Testing

/// Says nothing about its length, as `Sequence` allows.
private struct Pages: Sequence, Sendable {
    let count: Int
    var underestimatedCount = 0

    func makeIterator() -> Range<Int>.Iterator { (0 ..< count).makeIterator() }
}

/// A collection that knows its length and doesn't promise it, like a lazy filter.
private struct Chapters: RandomAccessCollection, Sendable {
    let count: Int
    var startIndex: Int { 0 }
    var endIndex: Int { count }
    var underestimatedCount: Int { 0 }

    subscript(position: Int) -> Int { position }
}

/// Gives one more element after the first `nil`.
private struct StartsAgain: Sequence, Sendable {
    struct Iterator: IteratorProtocol {
        let count: Int
        var calls = 0

        mutating func next() -> Int? {
            calls += 1
            return calls == count + 1 || calls > count + 2 ? nil : calls
        }
    }

    let count: Int

    func makeIterator() -> Iterator { Iterator(count: count) }
}

/// Never ends, and counts the elements it gave.
private final class Endless: Sequence, @unchecked Sendable {
    private let lock = NSLock()
    private var total = 0

    var elementsGiven: Int { lock.withLock { total } }

    func makeIterator() -> AnyIterator<Int> {
        AnyIterator { self.lock.withLock { self.total += 1; return self.total } }
    }
}

/// `singlePassYield` tells a long sequence from an endless one by a limit.
///
/// The limit was 10,000 elements for a sequence with a low
/// `underestimatedCount`, and couldn't be changed.
@Suite struct LongSequenceTests {

    private func failures<S: Sequence & Sendable>(
        _ sample: S,
        trials: Int = 1,
        suppressions: [LawSuppression] = [],
        sequenceOptions: SequenceLawOptions = SequenceLawOptions()
    ) async throws -> [CheckResult] where S.Element: Sendable {
        var results: [CheckResult] = []
        _ = try await recordedWarnings {
            results = try await checkIteratorProtocolPropertyLaws(
                using: Gen.always(sample),
                options: LawCheckOptions(budget: .custom(trials: trials), suppressions: suppressions),
                sequenceOptions: sequenceOptions
            )
        }
        #expect(results.count == 2)
        return results.filter(\.isViolation)
    }

    @Test(arguments: [9_999, 10_000, 1_000_000])
    func aSequenceThatEndsPasses(_ count: Int) async throws {
        #expect(try await failures(Pages(count: count)).isEmpty)
    }

    @Test func theLimitIsTheLongestSequenceThatPasses() async throws {
        let options = SequenceLawOptions(elementLimit: 50)
        #expect(try await failures(Pages(count: 50), sequenceOptions: options).isEmpty)

        let failed = try await failures(Pages(count: 51), sequenceOptions: options)
        #expect(failed.map(\.protocolLaw) == ["IteratorProtocol.singlePassYield"])
        let message = try #require(failed.first?.counterexample)
        #expect(message.contains("still going after 50 elements"), "got \(message)")
        #expect(message.contains("SequenceLawOptions.elementLimit"), "got \(message)")
    }

    /// As before, a sequence that promises many elements may give many more.
    @Test func aHighUnderestimatedCountRaisesTheLimit() async throws {
        let options = SequenceLawOptions(elementLimit: 50)
        let promising = Pages(count: 1_000, underestimatedCount: 10)
        #expect(try await failures(promising, sequenceOptions: options).isEmpty)
        let tooLong = Pages(count: 1_001, underestimatedCount: 10)
        #expect(try await failures(tooLong, sequenceOptions: options).count == 1)
    }

    /// The limit has to get there through every check that inherits the law.
    @Test(arguments: [(50, ["IteratorProtocol.singlePassYield"]), (100, [])])
    func aCollectionCheckPassesTheLimitOn(_ limit: Int, _ expected: [String]) async throws {
        var results: [CheckResult] = []
        _ = try await recordedWarnings {
            results = try await checkRandomAccessCollectionPropertyLaws(
                using: Gen.always(Chapters(count: 100)),
                options: LawCheckOptions(budget: .custom(trials: 1)),
                sequenceOptions: SequenceLawOptions(elementLimit: limit)
            )
        }
        #expect(results.filter(\.isViolation).map(\.protocolLaw) == expected)
    }

    /// `terminationStability` gave up at 10,000 elements, and passed.
    @Test func aLongSequenceThatStartsAgainIsReported() async throws {
        let failed = try await failures(StartsAgain(count: 20_000))
        #expect(failed.map(\.protocolLaw) == ["IteratorProtocol.terminationStability"])
        #expect(failed.first?.counterexample?.contains("returned nil then yielded") == true)
    }

    /// `terminationStability` reads it in 20 trials. `singlePassYield` fails in
    /// its first trial, and reads it again for the report.
    @Test func anEndlessSequenceIsReadToTheLimitOnlyByTheFirstTrial() async throws {
        let endless = Endless()
        let failed = try await failures(endless, trials: 20)
        #expect(failed.map(\.protocolLaw) == ["IteratorProtocol.singlePassYield"])
        #expect(endless.elementsGiven == (1_000_001 + 19 * 10_001) + 2 * 1_000_001)
    }

    /// Its author said that it never ends. One with a `UInt16` counter would
    /// overflow on the way to the limit, and stop the test run.
    @Test func anEndlessSequenceIsNotReadThatFarWhenTheLawIsSkipped() async throws {
        let endless = Endless()
        let skip = LawSuppression.skip(.iteratorProtocol(.singlePassYield), reason: "endless on purpose")
        #expect(try await failures(endless, trials: 20, suppressions: [skip]).isEmpty)
        #expect(endless.elementsGiven == 20 * 10_001)
    }
}
