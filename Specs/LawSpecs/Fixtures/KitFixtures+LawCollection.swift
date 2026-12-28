// swiftlint:disable unused_declaration - the scenarios show these types and the laws read their members

struct SongList: Collection, Sampled {
    static let samples = [Self(songs: ["Intro", "Finale"])]

    let songs: [String]
    let startIndex = 0

    var endIndex: Int { songs.count }
    var count: Int { songs.count + 1 }

    func index(after index: Int) -> Int { index + 1 }

    subscript(position: Int) -> String { songs[position] }
}

struct ScoreRanking: Collection, Sampled {
    static let samples = [Self(scores: [10, 30])]

    let scores: [Int]
    let startIndex = 0

    var endIndex: Int { scores.count }

    func index(after index: Int) -> Int { index + 1 }

    subscript(position: Int) -> Int { scores[position] }

    func makeIterator() -> Array<Int>.Iterator {
        scores.sorted(by: >).makeIterator()
    }
}

struct BookChapters: BidirectionalCollection, Sampled {
    static let samples = [Self(titles: ["Start", "End"])]

    let titles: [String]
    let startIndex = 0

    var endIndex: Int { titles.count }

    func index(after index: Int) -> Int { index + 1 }
    func index(before index: Int) -> Int { index }

    subscript(position: Int) -> String { titles[position] }
}

struct LaunchCountdown: Sequence, IteratorProtocol, Sampled {
    static let samples = [Self(remaining: 3)]

    var remaining: Int

    mutating func next() -> Int? {
        remaining -= 1
        return remaining == 0 ? nil : remaining
    }
}

struct TicketNumbers: Sequence, IteratorProtocol, Sampled {
    static let samples = [Self(last: 0)]

    var last: Int

    mutating func next() -> Int? {
        last += 1
        return last
    }
}

struct GuestList: Sequence, Sampled {
    static let samples = [Self(names: ["Ana", "Ben"])]

    let names: [String]
    let underestimatedCount = 5

    func makeIterator() -> Array<String>.Iterator {
        names.makeIterator()
    }
}

struct PageNumbers: Sequence, Sampled {
    static let samples = [Self(pages: 10_000)]

    let pages: Int

    func makeIterator() -> ClosedRange<Int>.Iterator {
        (1 ... pages).makeIterator()
    }
}

struct ProductTags: SetAlgebra, Sampled {
    static let samples = [Self(names: ["new"]), Self(names: ["new", "sale"]), Self(names: ["gift"])]

    var names: Set<String> = []

    func union(_ other: Self) -> Self {
        Self(names: names.union(other.names))
    }

    mutating func formUnion(_ other: Self) {
        names.formIntersection(other.names)
    }
}

enum SupportPlan: CaseIterable, Sampled {
    case free, team, business

    static let allCases: [Self] = [.free, .team]
    static let samples: [Self] = [.free, .team, .business]
}

enum SaleSeason: CaseIterable, Sampled {
    case spring, summer, autumn, winter

    static let allCases: [Self] = [.spring, .summer, .autumn, .winter, .winter]
    static let samples: [Self] = [.spring, .summer, .autumn, .winter]
}

struct WaitingList: RangeReplaceableCollection, Sampled {
    static let samples = [Self(names: ["Ana", "Ben"])]

    var names: [String] = []

    var startIndex: Int { 0 }
    var endIndex: Int { names.count }

    func index(after index: Int) -> Int { index + 1 }

    subscript(position: Int) -> String { names[position] }

    mutating func replaceSubrange(_ range: Range<Int>, with others: some Collection<String>) {
        names.replaceSubrange(range, with: others)
    }

    mutating func insert(_ name: String, at _: Int) {
        names.append(name)
    }
}

/// The types of the feature about collections.
extension KitFixtures {
    static let forCollections = [
        KitFixture("SongList", checks: ["Collection": .collection(samplesOf: SongList.self)]),
        KitFixture("ScoreRanking", checks: ["Collection": .collection(samplesOf: ScoreRanking.self)]),
        KitFixture("BookChapters", checks: [
            "BidirectionalCollection": .bidirectionalCollection(samplesOf: BookChapters.self),
        ]),
        KitFixture("WaitingList", checks: [
            "RangeReplaceableCollection": .rangeReplaceableCollection(samplesOf: WaitingList.self),
        ]),
        KitFixture("LaunchCountdown", checks: ["Sequence": .sequence(samplesOf: LaunchCountdown.self)]),
        KitFixture("TicketNumbers", checks: ["Sequence": .sequence(samplesOf: TicketNumbers.self)]),
        KitFixture("GuestList", checks: ["Sequence": .sequence(samplesOf: GuestList.self)]),
        KitFixture("PageNumbers", checks: ["Sequence": .sequence(samplesOf: PageNumbers.self)]),
        KitFixture("ProductTags", checks: ["SetAlgebra": .setAlgebra(samplesOf: ProductTags.self)]),
        KitFixture("SupportPlan", checks: ["CaseIterable": .caseIterable(samplesOf: SupportPlan.self)]),
        KitFixture("SaleSeason", checks: ["CaseIterable": .caseIterable(samplesOf: SaleSeason.self)]),
    ]
}

// swiftlint:enable unused_declaration
