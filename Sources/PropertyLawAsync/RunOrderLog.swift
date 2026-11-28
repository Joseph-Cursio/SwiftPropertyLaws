import Foundation
import PropertyLawKit

/// Test seam: the order and threading model each run started in this task's
/// scope was given, so a test can check that a law passes its trial's
/// schedule on. The laws' own outcomes cannot show it for an operator that
/// behaves the same in every order.
final class RunOrderLog: @unchecked Sendable {
    @TaskLocal static var current: RunOrderLog?

    private let lock = NSLock()
    private var recorded: [JobOrder] = []
    private var recordedThreading: [ThreadingModel] = []

    var orders: [JobOrder] {
        lock.lock()
        defer { lock.unlock() }
        return recorded
    }

    var threadingModels: [ThreadingModel] {
        lock.lock()
        defer { lock.unlock() }
        return recordedThreading
    }

    func record(_ order: JobOrder, _ threading: ThreadingModel) {
        lock.lock()
        recorded.append(order)
        recordedThreading.append(threading)
        lock.unlock()
    }
}
