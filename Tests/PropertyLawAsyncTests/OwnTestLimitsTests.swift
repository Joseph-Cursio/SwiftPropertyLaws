import Foundation
@testable import PropertyLawAsync
import PropertyLawKit
import Testing

/// What seeds don't change, as the README says. If one of these fails, more
/// races are found than it promises, and it needs a new text.
struct OwnTestLimitsTests {
    private actor Diary {
        private(set) var entries = ""

        func note(_ entry: String) {
            entries += entry
        }
    }

    /// Every order of `body`'s notes that one of 201 runs gave.
    private static func orders(
        _ threading: ThreadingModel = .splitAtHops,
        of body: @escaping @Sendable (Diary, LawClock) async throws -> Void
    ) async throws -> Set<String> {
        let seen = Seen()
        try await withJobOrders(threading: threading) { clock in
            let diary = Diary()
            try await body(diary, clock)
            seen.add(await diary.entries)
        }
        return seen.all
    }

    private final class Seen: @unchecked Sendable {
        private let lock = NSLock()
        private var orders: Set<String> = []

        var all: Set<String> {
            lock.lock()
            defer { lock.unlock() }
            return orders
        }

        func add(_ order: String) {
            lock.lock()
            orders.insert(order)
            lock.unlock()
        }
    }

    /// The body's own call takes its place at the actor at once, and the task has
    /// not begun.
    @Test(arguments: [ThreadingModel.splitAtHops, .singleThreaded])
    func aCallRightAfterATaskIsStartedGetsToTheActorFirst(_ threading: ThreadingModel) async throws {
        let orders = try await Self.orders(threading) { diary, _ in
            let task = Task { await diary.note("T") }
            await diary.note("B")
            await task.value
        }
        #expect(orders == ["BT"])
    }

    /// The remedy that the README gives.
    @Test(arguments: [ThreadingModel.splitAtHops, .singleThreaded])
    func twoTasksGetToTheActorInEitherOrder(_ threading: ThreadingModel) async throws {
        let orders = try await Self.orders(threading) { diary, _ in
            let task = Task { await diary.note("T") }
            async let call: Void = diary.note("B")
            _ = await (task.value, call)
        }
        #expect(orders == ["BT", "TB"])
    }

    /// Other tasks can run before the call does its work. They only can't get
    /// ahead of it at the same actor.
    @Test(arguments: [ThreadingModel.splitAtHops, .singleThreaded])
    func aTaskCanRunWhileTheCallIsOnItsWay(_ threading: ThreadingModel) async throws {
        let seen = Seen()
        try await withJobOrders(threading: threading) { _ in
            let other = Diary()
            let diary = Diary()
            let task = Task { await other.note("T") }
            await diary.note("B")
            seen.add(await other.entries)
            await task.value
        }
        #expect(seen.all == ["", "T"])
    }

    /// Time decides which pause ends first, and the one that began first if they
    /// end at the same moment.
    @Test(arguments: [ThreadingModel.splitAtHops, .singleThreaded])
    func theOrderInWhichPausesEndIsFixed(_ threading: ThreadingModel) async throws {
        let orders = try await Self.orders(threading) { diary, clock in
            async let first: Void = {
                try? await clock.sleep(for: .milliseconds(1_000))
                await diary.note("1")
            }()
            try await clock.sleep(for: .milliseconds(1))
            try await clock.sleep(for: .milliseconds(999))
            await diary.note("2")
            await first
        }
        #expect(orders == ["12"])
    }

    /// The laws pass no report, and go on as they did.
    @Test func withoutAReportATaskIsWokenAndNotCancelled() async throws {
        for report in [nil, RunReport()] {
            let wasCancelled = Latch()
            let wasWoken = Latch()
            try await runInVirtualTime(report: report) { clock in
                _ = Task {
                    try? await clock.sleep(for: .seconds(60))
                    if Task.isCancelled { wasCancelled.set() }
                    wasWoken.set()
                }
            }
            #expect(wasWoken.isSet)
            #expect(wasCancelled.isSet == (report != nil))
        }
    }
}
