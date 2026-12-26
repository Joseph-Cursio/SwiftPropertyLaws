import PropertyLawKit

struct Adjustment: Comparable {
    let cents: Int

    static func < (left: Self, right: Self) -> Bool {
        abs(left.cents) < abs(right.cents)
    }
}

struct Reading: Equatable {
    let degrees: Int

    static func == (left: Self, right: Self) -> Bool {
        abs(left.degrees - right.degrees) <= 1
    }
}

struct Score: Comparable {
    let points: Int

    static func < (left: Self, right: Self) -> Bool {
        left.points <= right.points
    }
}

struct Appointment: Equatable {
    let day: Int
    let hour: Int

    static let all = (1 ... 3).flatMap { day in
        (9 ... 11).map { Self(day: day, hour: $0) }
    }
}

struct Playlist: Collection {
    let length: Int

    var startIndex: Int { 0 }
    var endIndex: Int { length }
    var count: Int { length == 7 ? 6 : length }

    subscript(position: Int) -> String { "Track \(position)" }
    func index(after position: Int) -> Int { position + 1 }
}

struct DatabaseIsLocked: Error {}

struct WarehousePlace: Hashable {
    let aisle: Int
    let shelf: Int

    func hash(into hasher: inout Hasher) {
        hasher.combine(aisle)
    }
}

struct Contact: Equatable {
    let email: String
    let addedOn: Int

    static let all = [
        Self(email: "ana@example.com", addedOn: 1),
        Self(email: "ben@example.com", addedOn: 2),
        Self(email: "ana@example.com", addedOn: 3),
    ]

    static func == (left: Self, right: Self) -> Bool {
        left.email == right.email
    }
}

/// The types of the features about where a law's inputs come from.
extension KitFixtures {
    static let forInput = [
        KitFixture("Adjustment", checks: ["Comparable": .comparable { Adjustment(cents: $0) }]),
        KitFixture("Reading", checks: ["Equatable": .equatable { Reading(degrees: $0) }]),
        KitFixture("Score", checks: ["Comparable": .comparable { Score(points: $0) }]),
        KitFixture("Appointment", checks: [:]),
        KitFixture("Contact", checks: [:]),
        KitFixture("Playlist", checks: [:]),
        KitFixture("WarehousePlace", checks: [:]),
    ]
}
