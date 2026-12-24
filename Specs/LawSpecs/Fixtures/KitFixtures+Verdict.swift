import Foundation
import Gherkin
import PropertyBased
import PropertyLawKit

struct Price: Hashable {
    let cents: Int

    static func == (left: Self, right: Self) -> Bool {
        left.cents / 100 == right.cents / 100
    }
}

struct PackingItem: Identifiable {
    let number: Int

    var id: UUID { UUID() }
}

struct Parcel: Hashable {
    let number: Int

    func hash(into hasher: inout Hasher) {
        hasher.combine("parcel")
    }
}

struct SensorReading: Hashable {
    let celsius: Double

    init(raw: Int) {
        celsius = raw < 0 ? .nan : Double(raw) / 2
    }
}

struct StockCount: Equatable {
    let units: Int

    static func == (left: Self, right: Self) -> Bool {
        left.units == right.units && left.units < 1_000
    }
}

struct RoomTemperature: Equatable {
    let degrees: Int

    static func == (left: Self, right: Self) -> Bool {
        abs(left.degrees - right.degrees) <= 1
    }
}

struct TurnOrder: Sequence {
    let players: Int

    func makeIterator() -> Turns { Turns(players: players) }
}

struct Turns: IteratorProtocol {
    let players: Int
    var turn = 0

    mutating func next() -> Int? {
        turn = (turn + 1) % (players + 1)
        return turn == 0 ? nil : turn
    }
}

struct QueueTicket: Strideable {
    let number: Int

    static func < (left: Self, right: Self) -> Bool {
        left.number <= right.number
    }

    func distance(to other: Self) -> Int { other.number - number }
    func advanced(by steps: Int) -> Self { Self(number: number + steps) }
}

/// The types of the features about failures, suppressions and replay.
extension KitFixtures {
    static let forVerdict = [
        KitFixture("Price", checks: [
            "Equatable": .equatable { Price(cents: $0) },
            "Hashable": .hashable { Price(cents: $0) },
        ]),
        KitFixture("PackingItem", checks: [
            "Identifiable": .drawn { numbers, options, _ in
                try await checkIdentifiablePropertyLaws(using: numbers.map(PackingItem.init(number:)), options: options)
            },
        ]),
        KitFixture("Parcel", checks: ["Hashable": .hashable { Parcel(number: $0) }]),
        KitFixture("QueueTicket", checks: [
            "Comparable": .comparable { QueueTicket(number: $0) },
            "Strideable": .drawn { numbers, options, laws in
                try await checkStrideablePropertyLaws(
                    using: numbers.map(QueueTicket.init(number:)),
                    strideGenerator: Gen<Int>.int(in: -10 ... 10),
                    options: options,
                    laws: laws
                )
            },
        ]),
        KitFixture("SensorReading", checks: [
            "Equatable": .equatable { SensorReading(raw: $0) },
            "Hashable": .hashable { SensorReading(raw: $0) },
        ]),
        KitFixture("StockCount", checks: ["Equatable": .equatable { StockCount(units: $0) }]),
        KitFixture("RoomTemperature", checks: ["Equatable": .equatable { RoomTemperature(degrees: $0) }]),
        KitFixture("TurnOrder", checks: [
            "IteratorProtocol": .drawn { numbers, options, _ in
                try await checkIteratorProtocolPropertyLaws(
                    using: numbers.map(TurnOrder.init(players:)), options: options
                )
            },
            "Sequence": .drawn { numbers, options, laws in
                try await checkSequencePropertyLaws(
                    using: numbers.map(TurnOrder.init(players:)), options: options, laws: laws
                )
            },
        ]),
    ]
}

private extension KitCheck {
    /// For a check that has no walked form: it needs numbers drawn at random.
    static func drawn(
        _ check: @escaping @Sendable (
            Generator<Int, Shrink.Integer<Int>>, LawCheckOptions, LawSelection
        ) async throws -> [CheckResult]
    ) -> Self {
        .fromNumbers { inputs, options, laws in
            guard case let .drawn(numbers) = inputs else {
                throw StepFailure("This check only takes values made from random numbers.")
            }
            return try await check(Gen<Int>.int(in: numbers), options, laws)
        }
    }
}
