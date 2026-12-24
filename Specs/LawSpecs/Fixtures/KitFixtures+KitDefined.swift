import PropertyLawKit

struct ClockHour: Group, Equatable {
    let hour: Int

    static let identity = Self(hour: 0)

    static func combine(_ left: Self, _ right: Self) -> Self {
        Self(hour: (left.hour + right.hour) % 12)
    }

    static func inverse(_ value: Self) -> Self {
        Self(hour: (12 - value.hour) % 12)
    }
}

struct HighScore: Semilattice, Equatable {
    let points: Int

    static let identity = Self(points: 0)

    static func combine(_ left: Self, _ right: Self) -> Self {
        Self(points: max(left.points, right.points))
    }
}

struct AverageRating: Semigroup, Equatable {
    let stars: Int

    static func combine(_ left: Self, _ right: Self) -> Self {
        Self(stars: (left.stars + right.stars) / 2)
    }
}

struct StockLevel: Monoid, Equatable {
    let units: Int

    static let identity = Self(units: 0)

    static func combine(_ left: Self, _ right: Self) -> Self {
        Self(units: left.units - right.units)
    }
}

struct LatestEdit: CommutativeMonoid, Equatable {
    let version: Int

    static let identity = Self(version: 0)

    static func combine(_ left: Self, _ right: Self) -> Self {
        right == identity ? left : right
    }
}

struct LikeCount: Semilattice, Equatable {
    let likes: Int

    static let identity = Self(likes: 0)

    static func combine(_ left: Self, _ right: Self) -> Self {
        Self(likes: left.likes + right.likes)
    }
}

struct StampCard: Semigroup, Equatable {
    let stamps: Int

    static func combine(_ left: Self, _ right: Self) -> Self {
        let total = left.stamps + right.stamps
        return Self(stamps: total > 49 ? 48 : total)
    }
}

struct CheckDigit: Ring, Equatable {
    let digit: Int

    static let zero = Self(digit: 0)
    static let one = Self(digit: 1)

    static func add(_ left: Self, _ right: Self) -> Self {
        Self(digit: (left.digit + right.digit) % 11)
    }

    static func multiply(_ left: Self, _ right: Self) -> Self {
        Self(digit: (left.digit * right.digit) % 11)
    }

    static func negate(_ value: Self) -> Self {
        Self(digit: (11 - value.digit) % 11)
    }
}

/// The types of the features about the kit's own protocols.
extension KitFixtures {
    static let forKitDefined = forAlgebra + forInvariants + forCopies

    private static let forAlgebra = [
        KitFixture("ClockHour", checks: [
            "Semigroup": .semigroup { ClockHour(hour: $0) },
            "Monoid": .monoid { ClockHour(hour: $0) },
            "Group": .group { ClockHour(hour: $0) },
        ]),
        KitFixture("HighScore", checks: ["Semilattice": .semilattice { HighScore(points: $0) }]),
        KitFixture("CheckDigit", checks: ["Ring": .ring { CheckDigit(digit: $0) }]),
        KitFixture("AverageRating", checks: ["Semigroup": .semigroup { AverageRating(stars: $0) }]),
        KitFixture("StockLevel", checks: ["Monoid": .monoid { StockLevel(units: $0) }]),
        KitFixture("LatestEdit", checks: ["CommutativeMonoid": .commutativeMonoid { LatestEdit(version: $0) }]),
        KitFixture("LikeCount", checks: ["Semilattice": .semilattice { LikeCount(likes: $0) }]),
        KitFixture("StampCard", checks: ["Semigroup": .semigroup { StampCard(stamps: $0) }]),
    ]
}
