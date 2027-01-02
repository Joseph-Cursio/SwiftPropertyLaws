import Foundation

/// A continuation parked by one task and resumed later by another, from any
/// thread. `stored` is set once the continuation is in the slot.
final class ContinuationSlot: @unchecked Sendable {
    let stored = Latch()
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, Never>?

    /// Park the calling task here until ``resume()``.
    func park() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            store(continuation)
        }
    }

    /// Park the task that `continuation` belongs to, for a caller that must
    /// suspend where it is, isolated to its own actor.
    func store(_ continuation: CheckedContinuation<Void, Never>) {
        lock.lock()
        self.continuation = continuation
        lock.unlock()
        stored.set()
    }

    /// Resume the parked task, if one is parked.
    func resume() {
        lock.lock()
        let parked = continuation
        continuation = nil
        lock.unlock()
        parked?.resume()
    }

    /// The same from Dispatch. Called on the run's thread once the task is
    /// parked, this is sure to take the task out of the run: a continuation that
    /// Dispatch resumes before its task has suspended doesn't.
    func resumeFromOutside() {
        outsideQueue.async { self.resume() }
    }
}
