import Foundation

// swiftlint:disable unused_declaration - the scenarios show these types and the laws read their members

struct FilledParcel: Equatable {
    let grams: Int

    static func == (left: Self, right: Self) -> Bool {
        left.grams > 0 && left.grams == right.grams
    }
}

struct HeavierParcel: Equatable {
    let grams: Int

    static func == (left: Self, right: Self) -> Bool {
        left.grams > right.grams
    }
}

struct HeavyEnoughParcel: Equatable {
    let grams: Int

    static func == (left: Self, right: Self) -> Bool {
        left.grams >= right.grams
    }
}

struct SimilarParcel: Equatable {
    let grams: Int

    static func == (left: Self, right: Self) -> Bool {
        abs(left.grams - right.grams) <= 1
    }
}

struct MislabelledParcel: Equatable {
    let grams: Int

    static func == (left: Self, right: Self) -> Bool {
        left.grams == right.grams
    }

    static func != (_: Self, _: Self) -> Bool {
        true
    }
}

struct CustomerEmail: Hashable, Sampled {
    static let samples = [Self(text: "ana@example.com"), Self(text: "Ana@Example.com")]

    let text: String

    static func == (left: Self, right: Self) -> Bool {
        left.text.lowercased() == right.text.lowercased()
    }
}

struct LoginToken: Hashable, Sampled {
    static let samples = [Self(number: 1)]

    let number: Int

    func hash(into hasher: inout Hasher) {
        hasher.combine(UUID())
    }
}

struct ShelfPosition: Hashable {
    let row: Int

    func hash(into hasher: inout Hasher) {
        hasher.combine(0)
    }
}

enum ParcelStatus: CaseIterable {
    case packed, sent, delivered
}

struct EarlyTask: Comparable {
    let due: Int

    static func < (left: Self, right: Self) -> Bool {
        left.due <= right.due
    }
}

struct SmallTask: Comparable {
    let due: Int

    static func < (left: Self, right: Self) -> Bool {
        abs(left.due) < abs(right.due)
    }
}

struct WeeklyTask: Comparable {
    let due: Int

    static func < (left: Self, right: Self) -> Bool {
        (right.due - left.due + 3) % 3 == 1
    }
}

struct ReversibleTask: Comparable {
    let due: Int

    static func < (left: Self, right: Self) -> Bool {
        left.due < right.due
    }

    static func > (left: Self, right: Self) -> Bool {
        left.due >= right.due
    }
}

struct ShopVisitor: Identifiable, Sampled {
    static let samples = [Self(name: "Ana")]

    let name: String

    var id: UUID {
        UUID()
    }
}

struct RefundTotal: AdditiveArithmetic {
    static let zero = Self(cents: 0)

    let cents: Int

    static func + (left: Self, right: Self) -> Self {
        Self(cents: left.cents + right.cents)
    }

    static func - (left: Self, right: Self) -> Self {
        Self(cents: max(0, left.cents - right.cents))
    }
}

struct RoundedTotal: AdditiveArithmetic {
    static let zero = Self(cents: 0)

    let cents: Int

    static func + (left: Self, right: Self) -> Self {
        Self(cents: (left.cents + right.cents) / 5 * 5)
    }

    static func - (left: Self, right: Self) -> Self {
        Self(cents: left.cents - right.cents)
    }
}

/// The types of the features about what the standard library's laws catch.
extension KitFixtures {
    static let forLaw = forEquality + forOrdering + forNumbers + forRoundTrips + forCollections

    private static let forEquality = [
        KitFixture("FilledParcel", checks: ["Equatable": .equatable { FilledParcel(grams: $0) }]),
        KitFixture("HeavierParcel", checks: ["Equatable": .equatable { HeavierParcel(grams: $0) }]),
        KitFixture("HeavyEnoughParcel", checks: ["Equatable": .equatable { HeavyEnoughParcel(grams: $0) }]),
        KitFixture("SimilarParcel", checks: ["Equatable": .equatable { SimilarParcel(grams: $0) }]),
        KitFixture("MislabelledParcel", checks: ["Equatable": .equatable { MislabelledParcel(grams: $0) }]),
        KitFixture("CustomerEmail", checks: ["Hashable": .hashable(samplesOf: CustomerEmail.self)]),
        KitFixture("LoginToken", checks: ["Hashable": .hashable(samplesOf: LoginToken.self)]),
        KitFixture("ShelfPosition", checks: ["Hashable": .hashable { ShelfPosition(row: $0) }]),
        KitFixture("ParcelStatus", checks: ["Hashable": .hashable { ParcelStatus.allCases[$0] }]),
        KitFixture("ShopVisitor", checks: ["Identifiable": .identifiable(samplesOf: ShopVisitor.self)]),
    ]

    private static let forOrdering = [
        KitFixture("EarlyTask", checks: ["Comparable": .comparable { EarlyTask(due: $0) }]),
        KitFixture("SmallTask", checks: ["Comparable": .comparable { SmallTask(due: $0) }]),
        KitFixture("WeeklyTask", checks: ["Comparable": .comparable { WeeklyTask(due: $0) }]),
        KitFixture("ReversibleTask", checks: ["Comparable": .comparable { ReversibleTask(due: $0) }]),
    ]

    private static let forNumbers = [
        KitFixture("RefundTotal", checks: ["AdditiveArithmetic": .additiveArithmetic { RefundTotal(cents: $0) }]),
        KitFixture("RoundedTotal", checks: ["AdditiveArithmetic": .additiveArithmetic { RoundedTotal(cents: $0) }]),
    ]
}

// swiftlint:enable unused_declaration
