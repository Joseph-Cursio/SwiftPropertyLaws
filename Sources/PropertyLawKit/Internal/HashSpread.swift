/// Whether the values drawn share too few hashes, for `Hashable.distribution`.
///
/// The values are grouped by hash and compared with `==` inside each group. A
/// `Set` of them would be shorter, but the values are the caller's, and the
/// standard library stops the process when it finds a type that breaks
/// `Hashable`'s rules.
internal struct HashSpread<Value: Hashable> {
    /// The values that gave one hash.
    private struct Group {
        /// Once this many different values share a hash, that is a poor hash
        /// whatever the exact number. The rest of its draws are counted as
        /// different values without being compared or kept, so the cost grows
        /// with the number of draws and not with its square.
        static var most: Int { 100 }

        var different: [Value] = []
        var valueCount = 0

        mutating func add(_ value: Value) {
            // A value that isn't equal to itself, such as a NaN, can't be told
            // from another one, so it isn't counted.
            // swiftlint:disable:next identical_operands
            guard value == value else { return }
            if different.count < Self.most {
                guard !different.contains(value) else { return }
                different.append(value)
            }
            valueCount += 1
        }
    }

    /// Fewer than one hash for this many different values is a failure.
    private static var valuesPerHash: Int { 10 }

    private let draws: Int
    private var groups: [Int: Group] = [:]
    /// There are already enough hashes for the most values the draws can hold,
    /// so nothing more needs to be compared or kept.
    private var isSettled = false

    init(draws: Int) {
        self.draws = draws
    }

    mutating func record(_ value: Value) {
        guard !isSettled else { return }
        groups[value.hashValue, default: Group()].add(value)
        if groups.count * Self.valuesPerHash >= draws {
            isSettled = true
            groups = [:]
        }
    }

    /// The number of hashes, and how many different values were seen to share
    /// one of them, if there are too few hashes.
    func crowding() -> (hashes: Int, sharingOne: Int)? {
        let values = groups.values.reduce(0) { $0 + $1.valueCount }
        guard values > groups.count * Self.valuesPerHash else { return nil }
        return (groups.count, groups.values.map(\.different.count).max() ?? 0)
    }
}
