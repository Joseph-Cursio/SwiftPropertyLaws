import Foundation
@testable import PropertyLawKit
import Testing

/// A counter that values can share.
private final class SharedCounter: @unchecked Sendable {
    var count = 0
}

/// `open` makes a counter that copies share. A change to it shows only once the value reads it.
private struct ReadsASharedCounter: ValueSemantic {
    enum Mutation: CaseIterable { case open, write, read }

    private var counter: SharedCounter?
    private var lastRead = 0

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.lastRead == rhs.lastRead }
    static func makeProbe() -> Self { Self() }

    static func apply(_ mutation: Mutation, to target: inout Self) {
        switch mutation {
        case .open: target.counter = SharedCounter()
        case .write: target.counter?.count += 1
        case .read: target.lastRead = target.counter?.count ?? 0
        }
    }
}

/// Makes its shared storage on the second change.
private struct SharesFromTheSecondChange: ValueSemantic {
    enum Mutation: CaseIterable { case add }

    private var changes = 0
    private var counter: SharedCounter?

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.changes == rhs.changes && lhs.counter?.count == rhs.counter?.count
    }

    static func makeProbe() -> Self { Self() }

    static func apply(_: Mutation, to target: inout Self) {
        target.changes += 1
        if let shared = target.counter {
            shared.count += 1
        } else if target.changes == 2 {
            target.counter = SharedCounter()
        }
    }
}

/// Breaks the promise of `makeProbe()`: no two probes are equal.
private struct NewIDEachTime: ValueSemantic {
    enum Mutation: CaseIterable { case add }

    private let id: UUID
    private var count = 0

    init(id: UUID) { self.id = id }

    static func makeProbe() -> Self { Self(id: UUID()) }
    static func apply(_: Mutation, to target: inout Self) { target.count += 1 }
}

/// What a trial of the copy laws is made of (`CopyRun`), and what follows for the verdict.
struct CopyRunTests {

    private static let copyLeaks = "ValueSemantic.copyMutationDoesNotLeak"
    private static let interleavedLeaks = "ValueSemantic.copyMutationDoesNotLeakUnderInterleaving"

    /// Only "open, copy, write to the copy, read the original" shows the leak. With two changes for each value, each
    /// list has one, and the three have to be drawn separately.
    @Test func aLeakIntoAChangedOriginalNeedsAChangeToItAfterTheCopy() async throws {
        let failures = try await counterexamples {
            try await checkValueSemanticPropertyLaws(for: ReadsASharedCounter.self, length: 2...2)
        }

        #expect(Array(failures.keys) == [Self.interleavedLeaks])
        let leak = try #require(failures[Self.interleavedLeaks])
        #expect(leak.contains("applying [open] to a probe first"), "\(leak)")
        #expect(leak.contains("applying [write] to a copy, then [read] to the original"), "\(leak)")
        #expect(leak.contains("replay of [open, read]"), "\(leak)")
    }

    @Test func storageMadeByTheSecondChangeIsCaught() async throws {
        let failures = try await counterexamples {
            try await checkValueSemanticPropertyLaws(
                for: SharesFromTheSecondChange.self,
                options: LawCheckOptions(budget: .sanity)
            )
        }

        #expect(failures.keys.sorted() == [Self.copyLeaks, Self.interleavedLeaks])
        let leak = try #require(failures[Self.copyLeaks])
        #expect(leak.contains("applying [add, add] to a probe, copying it"), "\(leak)")
    }

    /// Probes that a change leaves unequal are skipped. Fresh ones that differ are not.
    @Test func probesThatAreNeverEqualAreReported() async throws {
        let failures = try await counterexamples {
            try await checkValueSemanticPropertyLaws(
                for: NewIDEachTime.self,
                options: LawCheckOptions(budget: .sanity)
            )
        }

        #expect(failures.keys.sorted() == [Self.copyLeaks, Self.interleavedLeaks])
        let unequal = try #require(failures[Self.copyLeaks])
        #expect(unequal.contains("two independently-built probes are not equal"), "\(unequal)")
    }

    /// Every way to split the changes between "before the copy" and "after it" comes up.
    @Test func theChangesAreCutAtEveryPlace() {
        var random = SystemRandomNumberGenerator()
        var cuts: Set<Int> = []
        for _ in 0..<500 {
            let trial = CopyRun.trial(
                beforeCopy: [0, 1, 2, 3],
                toCopy: [0, 1, 2, 3],
                toOriginal: [0, 1, 2, 3],
                longest: 4,
                using: &random
            )
            #expect(trial.count == 2)
            guard let changed = trial.last else { continue }
            cuts.insert(changed.beforeCopy.count)
            #expect(changed.beforeCopy.count + changed.toCopy.count == 4)
            #expect(changed.beforeCopy.count + changed.toOriginal.count == 4)
        }
        #expect(cuts == [1, 2, 3])
    }
}
