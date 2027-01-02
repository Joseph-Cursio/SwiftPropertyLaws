import Foundation

/// Counts calls from any thread.
final class Tally: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0

    var total: Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }

    /// Add one, and return how many there are now.
    @discardableResult
    func add() -> Int {
        lock.lock()
        defer { lock.unlock() }
        count += 1
        return count
    }
}
