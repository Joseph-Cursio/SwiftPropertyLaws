import Foundation

/// What a run can say besides its body's result. The laws ignore it: a task
/// left parked is not by itself a fault of an operator.
final class RunReport: @unchecked Sendable {
    private let lock = NSLock()
    private var unfinished = false

    /// Whether a task of the run was still unfinished when the run returned
    /// its body's result: parked in the run for good, or away for longer than
    /// the run waited. One known to have been away ends the run as
    /// ``VirtualTimeError/escaped(at:evidence:)`` instead. A `Task.detached`
    /// is not counted (``RunMembership``).
    var leftATaskUnfinished: Bool {
        lock.lock()
        defer { lock.unlock() }
        return unfinished
    }

    func record(leftATaskUnfinished: Bool) {
        lock.lock()
        unfinished = leftATaskUnfinished
        lock.unlock()
    }
}
