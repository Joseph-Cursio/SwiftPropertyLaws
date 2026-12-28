import Foundation
@testable import PropertyLawKit
import Testing

/// Every receipt gets an ID of its own, so no two probes are equal. Nothing is shared.
private struct NumberedReceipt: ValueSemantic {
    enum Mutation: CaseIterable { case add }

    // swiftlint:disable:next unused_declaration - read only by the synthesized ==
    let id = UUID()
    var items = 0

    static func makeProbe() -> Self { Self() }
    static func apply(_: Mutation, to target: inout Self) { target.items += 1 }
}

private final class NumberedInvoice: DefensiveCopy, @unchecked Sendable {
    enum Mutation: CaseIterable { case add }

    private var receipt = NumberedReceipt()

    static func == (lhs: NumberedInvoice, rhs: NumberedInvoice) -> Bool { lhs.receipt == rhs.receipt }
    static func makeProbe() -> NumberedInvoice { NumberedInvoice() }
    static func apply(_: Mutation, to target: NumberedInvoice) { target.receipt.items += 1 }

    func copyUnderTest() -> NumberedInvoice {
        let copy = NumberedInvoice()
        copy.receipt = receipt
        return copy
    }
}

/// Some probes differ from the others, as when `makeProbe()` reads the time. `late` says which, counting from 1.
private struct TimedReceipt: ValueSemantic {
    enum Mutation: CaseIterable { case add }

    final class Probes: @unchecked Sendable {
        private let late: Set<Int>
        private var made = 0

        init(late: Set<Int>) { self.late = late }

        func nextIsLate() -> Bool {
            made += 1
            return late.contains(made)
        }
    }

    @TaskLocal static var probes = Probes(late: [])

    var minute = 0

    static func makeProbe() -> Self { Self(minute: probes.nextIsLate() ? 100 : 0) }
    static func apply(_: Mutation, to target: inout Self) { target.minute += 1 }
}

private final class TimedInvoice: DefensiveCopy, @unchecked Sendable {
    enum Mutation: CaseIterable { case add }

    private var receipt: TimedReceipt

    private init(_ receipt: TimedReceipt) { self.receipt = receipt }

    static func == (lhs: TimedInvoice, rhs: TimedInvoice) -> Bool { lhs.receipt == rhs.receipt }
    static func makeProbe() -> TimedInvoice { TimedInvoice(.makeProbe()) }
    static func apply(_: Mutation, to target: TimedInvoice) { target.receipt.minute += 1 }

    func copyUnderTest() -> TimedInvoice { TimedInvoice(receipt) }
}

/// Says which calls of a copy method leave the source alone, counting from 1.
private final class Calls: @unchecked Sendable {
    @TaskLocal static var current = Calls(harmless: 0..<0)

    private let harmless: Range<Int>
    private var made = 0

    init(harmless: Range<Int>) { self.harmless = harmless }

    func nextIsHarmless() -> Bool {
        made += 1
        return harmless.contains(made)
    }
}

/// The copy takes the items away from its source, except on the harmless calls. A fresh source has one to lose.
private final class HandsOverItsItems: DefensiveCopy, @unchecked Sendable {
    enum Mutation: CaseIterable { case add }

    private var items = [1]

    static func == (lhs: HandsOverItsItems, rhs: HandsOverItsItems) -> Bool { lhs.items == rhs.items }
    static func makeProbe() -> HandsOverItsItems { HandsOverItsItems() }
    static func apply(_: Mutation, to target: HandsOverItsItems) { target.items.append(1) }

    func copyUnderTest() -> HandsOverItsItems {
        let copy = HandsOverItsItems()
        copy.items = items
        if !Calls.current.nextIsHarmless() { items = [] }
        return copy
    }
}

/// The copy takes the songs away from its source, except on the harmless calls. A fresh source has none to lose.
private final class SometimesKeepsItsSongs: DefensiveCopy, @unchecked Sendable {
    enum Mutation: CaseIterable { case add }

    private var songs: [Int] = []

    static func == (lhs: SometimesKeepsItsSongs, rhs: SometimesKeepsItsSongs) -> Bool { lhs.songs == rhs.songs }

    static func makeProbe() -> SometimesKeepsItsSongs {
        let probe = SometimesKeepsItsSongs()
        probe.songs = Array(repeating: 1, count: TimedReceipt.makeProbe().minute)
        return probe
    }

    static func apply(_: Mutation, to target: SometimesKeepsItsSongs) { target.songs.append(1) }

    func copyUnderTest() -> SometimesKeepsItsSongs {
        let copy = SometimesKeepsItsSongs()
        copy.songs = songs
        if !Calls.current.nextIsHarmless() { songs = [] }
        return copy
    }
}

/// What the copy laws say when fresh probes aren't equal (issue #195).
///
/// Two of them blamed shared state that wasn't there: "applying [] to a copy, then [] to the original".
struct UnequalProbesTests {

    private static let unequal = "two independently-built probes are not equal before any mutation"
    private static let copyLeaks = "ValueSemantic.copyMutationDoesNotLeak"
    private static let interleavedLeaks = "ValueSemantic.copyMutationDoesNotLeakUnderInterleaving"
    private static let copyIsIndependent = "DefensiveCopy.copyIsIndependent"

    /// The report has two messages, for the failure as it was found and after shrinking.
    @Test func bothMessagesOfEachLawSayThatTheProbesDiffer() async throws {
        let options = LawCheckOptions(budget: .sanity)
        let value = await #expect(throws: PropertyLawViolation.self) {
            try await checkValueSemanticPropertyLaws(for: NumberedReceipt.self, length: 4...8, options: options)
        }
        let object = await #expect(throws: PropertyLawViolation.self) {
            try await checkDefensiveCopyPropertyLaws(for: NumberedInvoice.self, length: 4...8, options: options)
        }
        let results = (value?.results ?? []) + (object?.results ?? [])
        #expect(results.map(\.protocolLaw) == [Self.copyLeaks, Self.interleavedLeaks, Self.copyIsIndependent])
        for result in results {
            for message in [result.counterexample, result.shrunkFrom] {
                #expect(message?.contains(Self.unequal) == true, "\(result.protocolLaw): \(message ?? "nil")")
            }
        }
    }

    /// Only the first probe differs, so the trial passes when it is repeated. Nothing is known to be shared.
    @Test(arguments: [0...0, 4...8])
    func aFailureThatDoesNotRepeatIsNotCalledALeak(length: ClosedRange<Int>) async throws {
        let messages = try await firstTrialMessages(late: [1], length: length)
        #expect(messages.keys.sorted() == [Self.copyIsIndependent, Self.copyLeaks, Self.interleavedLeaks])
        for (law, message) in messages {
            #expect(message.contains("a trial failed, but not every time it was repeated"), "\(law): \(message)")
            #expect(message.contains("Check that `makeProbe()` returns an equal value"), "\(law): \(message)")
        }
    }

    /// The repeated trial fails too, and the probes compared after it are equal. No change was made to anything.
    @Test func aRunWithNoChangesIsNotCalledALeak() async throws {
        let messages = try await firstTrialMessages(late: [1, 3], length: 0...0)
        #expect(messages.count == 3)
        for (law, message) in messages {
            #expect(message.contains("a trial failed, but not every time it was repeated"), "\(law): \(message)")
        }
    }

    /// Whichever other probe differs too, the changes aren't held responsible, and the failure isn't dropped.
    @Test func unequalProbesAreNotBlamedOnTheChanges() async throws {
        for late in 3...20 {
            let messages = try await firstTrialMessages(late: [1, late], length: 4...8)
            #expect(messages[Self.interleavedLeaks] != nil, "\(late)")
        }
    }

    /// The first pair compared for the message is equal, and the second isn't.
    @Test func moreThanOnePairOfProbesIsCompared() async throws {
        let messages = try await firstTrialMessages(late: [1, 7], length: 0...0)
        #expect(messages.count == 3)
        for (law, message) in messages {
            #expect(message.contains(Self.unequal), "\(law): \(message)")
        }
    }

    /// The copy is faithful. Whichever later probe differs too, the copy method isn't said to change its source.
    @Test func unequalProbesAreNotBlamedOnTheCopyMethod() async throws {
        for late in 3...60 {
            let messages = try await firstTrialMessages(late: [1, late], length: 0...0)
            let message = try #require(messages[Self.copyIsIndependent])
            #expect(!message.contains("changes its source"), "\(late): \(message)")
        }
    }

    /// The probes are always equal. From some call on the copy method is harmless, and for one of these numbers that is
    /// when the message is written. The run that failed had only copied, so the copy method is still at fault.
    @Test func aCopyMethodAtFaultIsNotBlamedOnTheProbes() async throws {
        var blamed = 0
        for first in 3...100 {
            let message = try await copyMessage(of: SometimesKeepsItsSongs.self, length: 4...8, harmless: first..<1_000)
            #expect(!message.hasSuffix("to a probe, copy it."), "\(first): \(message)")
            if message.contains("copyUnderTest() changes its source") { blamed += 1 }
        }
        #expect(blamed > 0)
    }

    /// One probe differs, and it may be one of those compared for the message. The run that failed had two equal ones.
    @Test func aCopyMethodAtFaultIsNotHiddenByAnUnequalProbe() async throws {
        for late in 1...300 {
            let message = try await copyMessage(of: SometimesKeepsItsSongs.self, length: 4...8, late: late)
            #expect(!message.contains(Self.unequal), "\(late): \(message)")
        }
    }

    /// The trial and its repetition empty the source. The next call doesn't, and the one after it does.
    @Test func aCopyMethodIsTriedMoreThanOnce() async throws {
        let message = try await copyMessage(of: HandsOverItsItems.self, length: 0...0, harmless: 3..<4)
        #expect(message.contains("copyUnderTest() changes its source"), "\(message)")
    }

    /// The probes are equal here. Copying one empties it, which was reported as shared state after "applying []".
    @Test func aCopyThatEmptiesAFreshSourceIsReportedAsThat() async throws {
        let message = try await copyMessage(of: HandsOverItsItems.self, length: 0...8)
        #expect(message.contains("copyUnderTest() changes its source: after copying a fresh probe"), "\(message)")
    }

    /// What `copyIsIndependent` reports. Its calls and probes are the only ones made, and the seed is fixed.
    private func copyMessage<Value: DefensiveCopy & Sendable>(
        of _: Value.Type,
        length: ClosedRange<Int>,
        harmless: Range<Int> = 0..<0,
        late: Int = 0
    ) async throws -> String
    where Value.Mutation.AllCases: Sendable & RandomAccessCollection {
        let options = LawCheckOptions(
            budget: .sanity,
            seed: Seed(stateA: 1, stateB: 2, stateC: 3, stateD: 4),
            suppressions: [.skip(.defensiveCopy(.copyIsDistinctInstance), reason: "it would use some of the calls")]
        )
        let failures = try await Calls.$current.withValue(Calls(harmless: harmless)) {
            try await TimedReceipt.$probes.withValue(.init(late: [late])) {
                try await counterexamples {
                    try await checkDefensiveCopyPropertyLaws(for: Value.self, length: length, options: options)
                }
            }
        }
        return try #require(failures[Self.copyIsIndependent])
    }

    /// The message of each law when it runs one trial, and it alone uses the probes.
    private func firstTrialMessages(late: Set<Int>, length: ClosedRange<Int>) async throws -> [String: String] {
        var found: [String: String] = [:]
        for other in [ValueSemanticLaw.copyMutationDoesNotLeak, .copyMutationDoesNotLeakUnderInterleaving] {
            let options = LawCheckOptions(
                budget: .custom(trials: 1),
                suppressions: [.skip(.valueSemantic(other), reason: "it would use some of the probes")]
            )
            let failures = try await TimedReceipt.$probes.withValue(.init(late: late)) {
                try await counterexamples {
                    try await checkValueSemanticPropertyLaws(for: TimedReceipt.self, length: length, options: options)
                }
            }
            found.merge(failures) { _, new in new }
        }
        let options = LawCheckOptions(
            budget: .custom(trials: 1),
            suppressions: [.skip(.defensiveCopy(.copyIsDistinctInstance), reason: "it would use some of the probes")]
        )
        let failures = try await TimedReceipt.$probes.withValue(.init(late: late)) {
            try await counterexamples {
                try await checkDefensiveCopyPropertyLaws(for: TimedInvoice.self, length: length, options: options)
            }
        }
        found.merge(failures) { _, new in new }
        return found
    }
}
