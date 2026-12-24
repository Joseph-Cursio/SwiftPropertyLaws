import PropertyBased
import PropertyLawKit

/// Runs one protocol's laws on a fixture type.
enum KitCheck: Sendable {
    /// On values made from the scenario's numbers.
    case fromNumbers(@Sendable (KitInputs, LawCheckOptions, LawSelection) async throws -> [CheckResult])
    /// On values the fixture chooses itself, for a type no number describes.
    case ownValues(@Sendable (LawCheckOptions, LawSelection) async throws -> [CheckResult])

    /// Equatable's laws on the values `make` makes.
    static func equatable<Value: Equatable & Sendable>(
        _ make: @escaping @Sendable (Int) -> Value
    ) -> Self {
        .fromNumbers { inputs, options, _ in
            switch inputs {
            case let .drawn(numbers):
                try await checkEquatablePropertyLaws(using: Gen<Int>.int(in: numbers).map(make), options: options)

            case let .every(numbers):
                try await checkEquatablePropertyLaws(overEvery: every(numbers, make), options: options)
            }
        }
    }

    /// Hashable's laws on the values `make` makes.
    static func hashable<Value: Hashable & Sendable>(
        _ make: @escaping @Sendable (Int) -> Value
    ) -> Self {
        .fromNumbers { inputs, options, laws in
            switch inputs {
            case let .drawn(numbers):
                try await checkHashablePropertyLaws(
                    using: Gen<Int>.int(in: numbers).map(make), options: options, laws: laws
                )

            case let .every(numbers):
                try await checkHashablePropertyLaws(overEvery: every(numbers, make), options: options, laws: laws)
            }
        }
    }

    /// Comparable's laws on the values `make` makes.
    static func comparable<Value: Comparable & Sendable>(
        _ make: @escaping @Sendable (Int) -> Value
    ) -> Self {
        .fromNumbers { inputs, options, laws in
            switch inputs {
            case let .drawn(numbers):
                try await checkComparablePropertyLaws(
                    using: Gen<Int>.int(in: numbers).map(make), options: options, laws: laws
                )

            case let .every(numbers):
                try await checkComparablePropertyLaws(overEvery: every(numbers, make), options: options, laws: laws)
            }
        }
    }

    /// A value for each number, in order.
    static func every<Value: Sendable>(
        _ numbers: ClosedRange<Int>,
        _ make: (Int) -> Value
    ) -> Enumeration<Value> {
        Every.elements("value", in: numbers.map(make))
    }
}
