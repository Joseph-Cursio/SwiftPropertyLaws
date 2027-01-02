import Foundation

/// The body's result, set once from inside the run.
final class RunOutcome<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Result<Value, Error>?

    var result: Result<Value, Error>? {
        lock.lock()
        defer { lock.unlock() }
        return stored
    }

    func record(_ result: Result<Value, Error>) {
        lock.lock()
        stored = result
        lock.unlock()
    }
}
