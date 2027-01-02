/// ``withJobOrders(seeds:threading:allowsUnfinishedTasks:_:)`` was asked for
/// fewer orders than none. Thrown, as a trap would end every other test too.
struct NegativeSeedCount: Error, CustomStringConvertible {
    let seeds: Int

    var description: String { "withJobOrders can't try a negative number of seeds (\(seeds))." }
}
