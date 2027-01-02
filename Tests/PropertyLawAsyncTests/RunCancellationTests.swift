import Foundation
import PropertyBased
@testable import PropertyLawAsync
import Testing

/// A test that is cancelled, by a time limit say, ends at once, and a law check
/// doesn't.
struct RunCancellationTests {
    /// Calls `test` in a task of its own, which `test` can cancel.
    private static func cancelling(
        _ test: @escaping @Sendable (_ cancel: @escaping @Sendable () -> Void) async throws -> Void
    ) async -> Result<Void, any Error> {
        let box = ContinuationSlot()
        let handle = HandleBox()
        let task = Task {
            await box.park()
            try await test { handle.cancel() }
        }
        handle.hold(task)
        while !box.stored.isSet { await Task.yield() }
        box.resume()
        return await task.result
    }

    private final class HandleBox: @unchecked Sendable {
        private let lock = NSLock()
        private var task: Task<Void, any Error>?

        func hold(_ task: Task<Void, any Error>) {
            lock.lock()
            self.task = task
            lock.unlock()
        }

        func cancel() {
            lock.lock()
            let held = task
            lock.unlock()
            held?.cancel()
        }
    }

    @Test func aCancelledTaskTriesNoOrder() async {
        let calls = Tally()
        let result = await Self.cancelling { cancel in
            cancel()
            try await withJobOrders { _ in calls.add() }
        }
        #expect(throws: CancellationError.self) { try result.get() }
        #expect(calls.total == 0)
    }

    /// The order during which it is cancelled is the last.
    @Test func noOrderFollowsTheOneThatIsCancelled() async {
        let calls = Tally()
        let result = await Self.cancelling { cancel in
            try await withJobOrders { _ in
                if calls.add() == 3 { cancel() }
            }
        }
        #expect(throws: CancellationError.self) { try result.get() }
        #expect(calls.total == 3)
    }

    /// Otherwise it would take the million steps of the step limit.
    @Test func aLoopThatYieldsIsStopped() async {
        let turns = Tally()
        let result = await Self.cancelling { cancel in
            try await withJobOrders { _ in
                while !Task.isCancelled {
                    if turns.add() == 10 { cancel() }
                    await Task.yield()
                }
            }
        }
        #expect(throws: CancellationError.self) { try result.get() }
        #expect(turns.total < 20)
    }

    /// Nothing but the cancellation can end this before the grace window does.
    @Test func aBodyThatIsStuckIsStopped() async {
        let cancellation = RunCancellation()
        let lot = ParkingLot()
        outsideQueue.asyncAfter(deadline: .now() + .milliseconds(20)) { cancellation.request() }
        await #expect(throws: CancellationError.self) {
            try await runInVirtualTime(graceWindow: patience, cancellation: cancellation) { _ in
                await lot.park()
            }
        }
        lot.open()
    }

    /// The body is told, so that its cleanup runs.
    @Test func theBodyIsCancelledToo() async {
        let told = Latch()
        let result = await Self.cancelling { cancel in
            try await withJobOrders { clock in
                cancel()
                do {
                    try await clock.sleep(for: .seconds(1))
                } catch {
                    told.set()
                }
            }
        }
        #expect(throws: CancellationError.self) { try result.get() }
        #expect(told.isSet)
    }

    /// A check that obeyed would report laws as broken that hold.
    @Test func aLawCheckThatIsCancelledKeepsItsVerdict() async {
        let result = await Self.cancelling { cancel in
            cancel()
            #expect(Task.isCancelled)
            try await checkAsyncLifetimePropertyLaws(
                for: [Int].self, using: Gen<Int>.int(in: 0 ... 9).array(of: 0 ... 3)
            ) { source, _ in
                source.map { $0 + 1 }
            }
        }
        #expect(throws: Never.self) { try result.get() }
    }
}
