import Foundation

/// How far `terminationStability` reads.
///
/// An endless sequence passes that law, so the law would read one to the limit
/// in every trial: a billion elements at the default budget. After the first
/// one it reads at most 10,000 elements, or 100 times the `underestimatedCount`.
///
/// It starts there when `singlePassYield` is skipped, since the sequence may then
/// be endless on purpose. One with a `UInt16` counter overflows long before a
/// million elements, and that stops the test run.
internal final class StabilityLimit: @unchecked Sendable {
    private let lock = NSLock()
    private var limit: Int

    var current: Int { lock.withLock { limit } }

    init(_ limit: Int) { self.limit = limit }

    static func lowered(_ limit: Int) -> Int { Swift.min(limit, 10_000) }

    func lower() { lock.withLock { limit = Self.lowered(limit) } }
}
