/// The IDs of tasks known not to belong to any live run, for ``RunRegistry``.
///
/// Every outside task that is enqueued while a run is live lands here, so it
/// is bounded: past ``limit`` the oldest is dropped, and a dropped task is
/// judged by its ID alone, as all of them once were.
struct OutsideTasks {
    static let limit = 65_536

    private var known: Set<UInt64> = []
    /// The same IDs in the order they came, from `head` on.
    private var order: [UInt64] = []
    private var head = 0

    var count: Int { known.count }

    func contains(_ id: UInt64) -> Bool {
        known.contains(id)
    }

    mutating func insert(_ id: UInt64) {
        guard known.insert(id).inserted else { return }
        order.append(id)
        if known.count > Self.limit {
            dropOldest()
        }
    }

    /// Forget tasks older than every live run, whose IDs already say that
    /// they are not theirs. `floor` is the smallest root ID of a live run, and
    /// `nil` when none is live: then nothing needs remembering.
    mutating func prune(before floor: UInt64?) {
        guard let floor else {
            self = Self()
            return
        }
        while head < order.count, order[head] < floor {
            dropOldest()
        }
    }

    private mutating func dropOldest() {
        known.remove(order[head])
        head += 1
        // Now and then, so that dropping one stays cheap.
        if head > 1_024, head * 2 > order.count {
            order.removeFirst(head)
            head = 0
        }
    }
}
