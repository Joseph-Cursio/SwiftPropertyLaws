import Foundation
import PropertyBased
@testable import PropertyLawAsync
import Testing

/// What the code under test sees of the task that called: its task-local values,
/// and not its priority.
struct CallerContextTests {
    @TaskLocal private static var request: String?

    private final class Seen: @unchecked Sendable {
        private let lock = NSLock()
        private var values: Set<String?> = []

        var all: Set<String?> {
            lock.lock()
            defer { lock.unlock() }
            return values
        }

        func add(_ value: String?) {
            lock.lock()
            values.insert(value)
            lock.unlock()
        }
    }

    private static func context() -> String? {
        Test.current.map { "\($0.name) \(request ?? "none")" }
    }

    @Test func theBodyAndItsTasksSeeTheCallersValues() async throws {
        let expected = "theBodyAndItsTasksSeeTheCallersValues() 42"
        try await Self.$request.withValue("42") {
            try await withJobOrders(seeds: 3) { clock in
                #expect(Self.context() == expected)
                await Task { #expect(Self.context() == expected) }.value
                try await clock.sleep(for: .seconds(1))
                #expect(Self.context() == expected)
                async let child = Self.context()
                #expect(await child == expected)
            }
        }
    }

    /// The same path for the laws, so an expectation that fails in an operator
    /// counts against the right test.
    @Test func anOperatorInALawCheckSeesThemToo() async throws {
        let seen = Seen()
        try await Self.$request.withValue("42") {
            try await checkAsyncLifetimePropertyLaws(
                for: [Int].self, using: Gen<Int>.int(in: 0 ... 9).array(of: 1 ... 3)
            ) { source, _ in
                source.map { element in
                    seen.add(Self.context())
                    return element
                }
            }
        }
        #expect(seen.all == ["anOperatorInALawCheckSeesThemToo() 42"])
    }

    /// The caller's own binding ends with its call, not with a task that the run
    /// left behind: nothing but the tasks of the run holds the run's token.
    @Test func theCallerDoesNotKeepTheRunsToken() async throws {
        try await runInVirtualTime { _ in }
        #expect(RunMembership.token == nil)
    }

    // MARK: Priority

    /// Priorities decide the order in which an actor takes up what waits for it.
    /// With the caller's, one seed would be another order in each caller.
    @Test func theOrderDoesNotDependOnTheCallersPriority() async throws {
        actor Shared {
            private var total = 0

            func work() async {
                total += 1
                await pause()
            }

            // swiftlint:disable:next async_without_await - the call is the hop
            nonisolated func pause() async {
                // Nothing to do.
            }
        }

        func trace(_ order: JobOrder, calledAt priority: TaskPriority) async throws -> [ScheduleTrace.Step] {
            try await Task.detached(priority: priority) {
                let steps = ScheduleTrace()
                let base = try await runInVirtualTime(order: order, trace: steps) { _ in
                    let shared = Shared()
                    let low = Task(priority: .low) { for _ in 0 ..< 3 { await shared.work() } }
                    let high = Task(priority: .high) { for _ in 0 ..< 3 { await shared.work() } }
                    let inherited = Task { for _ in 0 ..< 3 { await shared.work() } }
                    _ = await (low.value, high.value, inherited.value)
                    return Task.basePriority
                }
                #expect(base == .medium)
                return steps.stepsBeforeVerdict
            }.value
        }

        for order in [JobOrder.fifo] + (1 ... 10).map(JobOrder.seeded) {
            let expected = try await trace(order, calledAt: .medium)
            for priority in [TaskPriority.background, .utility, .high] {
                #expect(try await trace(order, calledAt: priority) == expected, "\(order) called at \(priority)")
            }
        }
    }
}
