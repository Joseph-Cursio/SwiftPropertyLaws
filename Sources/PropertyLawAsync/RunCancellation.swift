import Foundation

/// Asks a run to end early, from any thread. The run's own thread looks at it
/// before each job. Cancelling the run's root task from another thread instead
/// would resume its tasks from there, which is an escape.
final class RunCancellation: @unchecked Sendable {
    private let lock = NSLock()
    private var requested = false

    var isRequested: Bool {
        lock.lock()
        defer { lock.unlock() }
        return requested
    }

    func request() {
        lock.lock()
        requested = true
        lock.unlock()
    }
}
