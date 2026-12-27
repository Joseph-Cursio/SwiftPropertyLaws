import Foundation
@testable import PropertyLawKit
import Testing

/// Copies take their numbers from one shared counter, which shows only when the original takes its next one. Three of
/// the four changes can't be repeated, so almost no sequence of eight is without them.
private struct StampedTickets: ValueSemantic, @unchecked Sendable {
    enum Mutation: CaseIterable { case open, takeTicket, close, sign }

    private final class Counter { var last = 0 }

    private let counter = Counter()
    private var ticket = 0
    private var stamp: UUID?

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.ticket == rhs.ticket && lhs.stamp == rhs.stamp }
    static func makeProbe() -> Self { Self() }

    static func apply(_ mutation: Mutation, to target: inout Self) {
        switch mutation {
        case .takeTicket:
            target.counter.last += 1
            target.ticket = target.counter.last

        case .open, .close, .sign:
            target.stamp = UUID()
        }
    }
}

/// As `StampedTickets`, beside a change that gives equal results half the time.
private struct TossedTickets: ValueSemantic, @unchecked Sendable {
    enum Mutation: CaseIterable { case takeTicket, toss }

    private final class Counter { var last = 0 }

    private let counter = Counter()
    private var ticket = 0
    private var isHeads = false

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.ticket == rhs.ticket && lhs.isHeads == rhs.isHeads }
    static func makeProbe() -> Self { Self() }

    static func apply(_ mutation: Mutation, to target: inout Self) {
        switch mutation {
        case .takeTicket:
            target.counter.last += 1
            target.ticket = target.counter.last

        case .toss: target.isHeads = Bool.random()
        }
    }
}

/// Each change to a shared list copies the list first, but forgets to one time in four.
private struct ForgetfulList: ValueSemantic, @unchecked Sendable {
    enum Mutation: CaseIterable { case add }

    private final class Items {
        var count: Int

        init(count: Int) { self.count = count }
    }

    private var items = Items(count: 0)

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.items.count == rhs.items.count }
    static func makeProbe() -> Self { Self() }

    static func apply(_: Mutation, to target: inout Self) {
        if !isKnownUniquelyReferenced(&target.items), Int.random(in: 1...4) > 1 {
            target.items = Items(count: target.items.count)
        }
        target.items.count += 1
    }
}

/// A page that shares its storage gets its own before it changes, and loses its title one time in four. Without a copy
/// its changes always give the same result.
private struct UntitledPage: ValueSemantic, @unchecked Sendable {
    enum Mutation: CaseIterable { case addLine, select }

    private final class Storage {
        var title = "Notes"
        var lines = 0
    }

    private var storage = Storage()
    private var isSelected = false

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.storage.title == rhs.storage.title && lhs.storage.lines == rhs.storage.lines
            && lhs.isSelected == rhs.isSelected
    }

    static func makeProbe() -> Self { Self() }

    static func apply(_ mutation: Mutation, to target: inout Self) {
        switch mutation {
        case .addLine:
            if !isKnownUniquelyReferenced(&target.storage) {
                let own = Storage()
                own.lines = target.storage.lines
                if Int.random(in: 1...4) == 1 { own.title = "" }
                target.storage = own
            }
            target.storage.lines += 1

        case .select: target.isSelected.toggle()
        }
    }
}

/// Every change makes an ID, and a copy changes what the original holds.
private struct SharedStamps: ValueSemantic, @unchecked Sendable {
    enum Mutation: CaseIterable { case stamp }

    private final class Stamps { var all: [UUID] = [] }

    private let stamps = Stamps()

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.stamps.all == rhs.stamps.all }
    static func makeProbe() -> Self { Self() }
    static func apply(_: Mutation, to target: inout Self) { target.stamps.all.append(UUID()) }
}

/// Neither its probes nor its changes can be repeated.
private struct NumberedNote: ValueSemantic {
    enum Mutation: CaseIterable { case stamp }

    private var id = UUID()

    static func makeProbe() -> Self { Self() }
    static func apply(_: Mutation, to target: inout Self) { target.id = UUID() }
}

/// Leaks that the interleaving law still finds although it allows for changes that can't be repeated
/// (`UnrepeatableChangeTests`).
struct UnrepeatableChangeLeakTests {

    private static let copyLeaks = "ValueSemantic.copyMutationDoesNotLeak"
    private static let interleavedLeaks = "ValueSemantic.copyMutationDoesNotLeakUnderInterleaving"

    /// The report names only the changes that show the leak, before shrinking too.
    @Test func aLeakBesideAChangeThatMakesANewIDIsCaught() async throws {
        let violation = await #expect(throws: PropertyLawViolation.self) {
            try await checkValueSemanticPropertyLaws(
                for: StampedTickets.self,
                length: 8...8,
                options: LawCheckOptions(budget: .sanity)
            )
        }
        let results = try #require(violation?.results)
        #expect(results.map(\.protocolLaw) == [Self.interleavedLeaks])
        let result = try #require(results.first)
        let leak = try #require(result.counterexample)
        #expect(leak.contains("applying [takeTicket] to a copy, then [takeTicket] to the original"), "\(leak)")
        let unshrunk = try #require(result.shrunkFrom)
        let onOriginal = try #require(unshrunk.components(separatedBy: ", then ").last)
        #expect(onOriginal.hasPrefix("[takeTicket"), "\(unshrunk)")
        for change in ["open", "close", "sign"] {
            #expect(!onOriginal.contains(change), "\(unshrunk)")
        }
    }

    /// One trial each time. A `toss` that is kept because it came out equal would hide the leak.
    @Test func aLeakBesideARandomChangeIsCaughtInOneTrial() async throws {
        var leaks = 0
        for _ in 0..<20 {
            let failures = try await failures(
                of: TossedTickets.self,
                length: 8...8,
                options: LawCheckOptions(budget: .custom(trials: 1))
            )
            if failures[Self.interleavedLeaks]?.contains("leaks shared mutable state across a copy") == true {
                leaks += 1
            }
        }
        #expect(leaks > 15)
    }

    /// A trial may pass when it is repeated. The changes come out the same each time, so it is the copy that leaks.
    @Test func aLeakThatShowsOnlyNowAndThenIsCaught() async throws {
        let failures = try await failures(of: ForgetfulList.self)
        #expect(failures.keys.sorted() == [Self.copyLeaks, Self.interleavedLeaks])
    }

    /// Replays that were copied would lose their titles too, and the changes would get the blame. The copy has to stay
    /// as it was for the leak to show, which few trials do.
    @Test func aLeakThatOnlyACopiedValueShowsIsCaught() async throws {
        let options = LawCheckOptions(budget: .standard)
        let failures = try await failures(of: UntitledPage.self, length: 16...16, options: options)
        #expect(failures.keys.sorted() == [Self.interleavedLeaks])
    }

    /// No change to the original can be repeated, so both laws look only at what the copy did to it.
    @Test func aLeakIsCaughtWhenNoChangeCanBeRepeated() async throws {
        let failures = try await failures(of: SharedStamps.self)
        #expect(failures.keys.sorted() == [Self.copyLeaks, Self.interleavedLeaks])
        let leak = try #require(failures[Self.interleavedLeaks])
        #expect(leak.contains("applying [stamp] to a copy, then [] to the original"), "\(leak)")
    }

    /// The probes are at fault here before any change is made, and both laws go on saying so.
    @Test func probesThatDifferAreStillReported() async throws {
        let failures = try await failures(of: NumberedNote.self)
        #expect(failures.keys.sorted() == [Self.copyLeaks, Self.interleavedLeaks])
        for (law, message) in failures {
            #expect(message.contains("two independently-built probes are not equal"), "\(law): \(message)")
        }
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
