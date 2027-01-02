@testable import PropertyLawAsync

/// A task from outside a run that waits for the run to resume it and then goes
/// on, by default to Dispatch.
final class ResumedByTheRun: Sendable {
    let resumedInTheRun = Latch()
    private let slot = ContinuationSlot()
    private let next: @Sendable () async -> Void

    init(thenDoing next: @escaping @Sendable () async -> Void = { await pauseOutside(milliseconds: 2) }) {
        self.next = next
    }

    /// Run a body that waits, holding the run's thread, until `start` has
    /// returned and the task waits; resumes it; and returns whether it
    /// finished. The task is newer than the run, or older with `beforeTheRun`.
    func verdict(
        beforeTheRun: Bool = false,
        startingWith start: @escaping @Sendable (@escaping @Sendable () async -> Void) async -> Void
    ) async throws -> Result<Bool, VirtualTimeError> {
        let running = Latch()
        let started = Latch()
        let done = Latch()
        let starting = Task { [slot, next, resumedInTheRun] in
            if !beforeTheRun {
                _ = try await running.isSet(within: patience)
            }
            await start {
                await slot.park()
                if VirtualTimeScheduler.current != nil {
                    resumedInTheRun.set()
                }
                await next()
                done.set()
            }
            started.set()
        }
        if beforeTheRun {
            _ = try await slot.stored.isSet(within: patience)
        }
        let ended = try await PropertyLawAsyncTests.verdict { [slot] _ in
            running.set()
            let giveUp = ContinuousClock.now.advanced(by: patience)
            while !(started.isSet && slot.stored.isSet), ContinuousClock.now < giveUp {
                restThisThread()
            }
            slot.resume()
            while !done.isSet, ContinuousClock.now < giveUp {
                await yieldAndRest()
            }
            return done.isSet
        }
        try await starting.value
        return ended
    }
}
