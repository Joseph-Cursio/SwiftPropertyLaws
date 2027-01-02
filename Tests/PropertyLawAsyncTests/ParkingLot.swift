import Foundation

/// Holds any number of parked tasks until the test lets them go, so a run can
/// leave them waiting for something nobody in it will do.
final class ParkingLot: @unchecked Sendable {
    private let lock = NSLock()
    private var parked: [CheckedContinuation<Void, Never>] = []
    private var isOpen = false

    func park() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            lock.lock()
            let goesOn = isOpen
            if !goesOn {
                parked.append(continuation)
            }
            lock.unlock()
            if goesOn {
                continuation.resume()
            }
        }
    }

    /// Let every task go, and every later one pass.
    func open() {
        lock.lock()
        isOpen = true
        let waiting = parked
        parked = []
        lock.unlock()
        for continuation in waiting {
            continuation.resume()
        }
    }
}
