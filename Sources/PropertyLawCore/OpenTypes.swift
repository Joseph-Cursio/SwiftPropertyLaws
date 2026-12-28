/// The types a resolver is working on, and the finished ones that lead back to
/// one of those, in the order they were started.
///
/// It finds which types lead back to each other. Those are known only bit by
/// bit: what a type is made of shows while its generator is derived. A type
/// whose own calls reach nothing further up is complete, together with
/// everything they do reach.
struct OpenTypes<ID: Hashable, Body> {

    struct Entry {
        let id: ID
        /// The types this one asked for that were open at the time.
        var asked: [ID] = []
        /// Nil while the type is being derived.
        var body: Body?
        /// The open types that the finished type is made of.
        var calls: [ID] = []
    }

    private var entries: [Entry] = []
    private var positions: [ID: Int] = [:]
    /// The positions of the types being derived, the innermost last.
    private var underWay: [Int] = []

    func contains(_ id: ID) -> Bool { positions[id] != nil }

    /// Notes that the type being derived asked for `id`, which is open.
    mutating func ask(for id: ID) {
        guard let current = underWay.last, !entries[current].asked.contains(id) else { return }
        entries[current].asked.append(id)
    }

    mutating func start(_ id: ID) {
        underWay.append(entries.count)
        add(Entry(id: id))
    }

    /// The types that the one being derived has asked for. It need not be made
    /// of all of them: the strategist may turn an initializer down at its second
    /// parameter.
    var asked: [ID] { underWay.last.map { entries[$0].asked } ?? [] }

    /// Ends the type being derived, which is made of `calls` among others.
    ///
    /// - Returns: its group, which it is the first of, when nothing in it leads
    ///   back to a type further up. The group stays open until `close(from:)`.
    ///   Otherwise nil, and the type stays open as a part of that other type's
    ///   group.
    mutating func finish(with body: Body, calling calls: [ID]) -> [Entry]? {
        let current = underWay.removeLast()
        entries[current].body = body
        entries[current].calls = calls
        guard let reached = reached(from: current) else { return nil }
        let group = reached.sorted().map { entries[$0] }
        // What it asked for and isn't made of may lead further up. The next one
        // to ask for that derives it again.
        remove(from: current)
        for entry in group { add(entry) }
        return group
    }

    /// The finished type at `current` and all that its calls lead to, or nil if
    /// that includes a type further up.
    private func reached(from current: Int) -> Set<Int>? {
        var reached: Set<Int> = [current]
        var unread = [current]
        while let next = unread.popLast() {
            for position in entries[next].calls.compactMap({ positions[$0] }) {
                if position < current { return nil }
                if reached.insert(position).inserted { unread.append(position) }
            }
        }
        return reached
    }

    /// Ends the type being derived, which can't be made. Every type started
    /// after it is forgotten, since it may have been given a call to this one.
    /// The next one to ask for it derives it again, without that call.
    ///
    /// - Returns: the forgotten types, without the one that failed.
    mutating func fail() -> [ID] {
        let failed = underWay.removeLast()
        let forgotten = entries[(failed + 1)...].map(\.id)
        remove(from: failed)
        return forgotten
    }

    /// Derives a finished type once more, while its group is still open.
    ///
    /// - Returns: how many types are open, for `endRetry(keeping:)`.
    mutating func retry(_ id: ID) -> Int {
        if let position = positions[id] { underWay.append(position) }
        return entries.count
    }

    /// Ends that, and forgets the types it started.
    mutating func endRetry(keeping count: Int) {
        underWay.removeLast()
        remove(from: count)
    }

    /// Closes a group, given its first type.
    mutating func close(from first: ID) {
        if let position = positions[first] { remove(from: position) }
    }

    private mutating func add(_ entry: Entry) {
        positions[entry.id] = entries.count
        entries.append(entry)
    }

    private mutating func remove(from position: Int) {
        for entry in entries[position...] { positions[entry.id] = nil }
        entries.removeSubrange(position...)
    }
}
