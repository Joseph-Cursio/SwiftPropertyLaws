import Foundation

/// What a run can say besides its body's result. The laws ignore it: a task
/// left parked is not by itself a fault of an operator.
final class RunReport: @unchecked Sendable {
    private let lock = NSLock()
    private var unfinished = false
    private var windingUp = false
    private var nested = false

    /// Whether the run is being ended by force: its body was cancelled, or a
    /// task asleep on its clock was woken before its time. What its tasks do from
    /// then on says nothing about the code under test. A body that has returned is
    /// not enough, as its other tasks still run what they have to do.
    var isWindingUp: Bool {
        lock.lock()
        defer { lock.unlock() }
        return windingUp
    }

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

    /// Whether the body tried to start a run inside this one. A law check that
    /// did so reports its laws as broken, which hides the reason.
    var refusedANestedRun: Bool {
        lock.lock()
        defer { lock.unlock() }
        return nested
    }

    func markNestedRun() {
        lock.lock()
        nested = true
        lock.unlock()
    }

    func markWindingUp() {
        lock.lock()
        windingUp = true
        lock.unlock()
    }

    func record(leftATaskUnfinished: Bool) {
        lock.lock()
        unfinished = leftATaskUnfinished
        lock.unlock()
    }
}
