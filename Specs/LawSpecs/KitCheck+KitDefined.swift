import Gherkin
import PropertyBased
import PropertyLawKit

/// The checks of the kit's algebraic protocols, on the values `make` makes from the scenario's numbers.
extension KitCheck {
    static func semigroup<Value: Semigroup & Equatable & Sendable>(
        _ make: @escaping @Sendable (Int) -> Value
    ) -> Self {
        .fromNumbers { inputs, options, laws in
            try requireNothingInherited(by: "Semigroup", laws)
            return switch inputs {
            case let .drawn(numbers):
                try await checkSemigroupPropertyLaws(using: drawn(numbers, make), options: options)

            case let .every(numbers):
                try await checkSemigroupPropertyLaws(overEvery: every(numbers, make), options: options)
            }
        }
    }

    static func monoid<Value: Monoid & Equatable & Sendable>(
        _ make: @escaping @Sendable (Int) -> Value
    ) -> Self {
        .fromNumbers { inputs, options, laws in
            switch inputs {
            case let .drawn(numbers):
                try await checkMonoidPropertyLaws(using: drawn(numbers, make), options: options, laws: laws)

            case let .every(numbers):
                try await checkMonoidPropertyLaws(overEvery: every(numbers, make), options: options, laws: laws)
            }
        }
    }

    static func commutativeMonoid<Value: CommutativeMonoid & Equatable & Sendable>(
        _ make: @escaping @Sendable (Int) -> Value
    ) -> Self {
        .fromNumbers { inputs, options, laws in
            switch inputs {
            case let .drawn(numbers):
                try await checkCommutativeMonoidPropertyLaws(
                    using: drawn(numbers, make), options: options, laws: laws
                )

            case let .every(numbers):
                try await checkCommutativeMonoidPropertyLaws(
                    overEvery: every(numbers, make), options: options, laws: laws
                )
            }
        }
    }

    static func group<Value: Group & Equatable & Sendable>(
        _ make: @escaping @Sendable (Int) -> Value
    ) -> Self {
        .fromNumbers { inputs, options, laws in
            switch inputs {
            case let .drawn(numbers):
                try await checkGroupPropertyLaws(using: drawn(numbers, make), options: options, laws: laws)

            case let .every(numbers):
                try await checkGroupPropertyLaws(overEvery: every(numbers, make), options: options, laws: laws)
            }
        }
    }

    static func semilattice<Value: Semilattice & Equatable & Sendable>(
        _ make: @escaping @Sendable (Int) -> Value
    ) -> Self {
        .fromNumbers { inputs, options, laws in
            switch inputs {
            case let .drawn(numbers):
                try await checkSemilatticePropertyLaws(using: drawn(numbers, make), options: options, laws: laws)

            case let .every(numbers):
                try await checkSemilatticePropertyLaws(overEvery: every(numbers, make), options: options, laws: laws)
            }
        }
    }

    static func ring<Value: Ring & Equatable & Sendable>(
        _ make: @escaping @Sendable (Int) -> Value
    ) -> Self {
        .fromNumbers { inputs, options, laws in
            try requireNothingInherited(by: "Ring", laws)
            return switch inputs {
            case let .drawn(numbers):
                try await checkRingPropertyLaws(using: drawn(numbers, make), options: options)

            case let .every(numbers):
                try await checkRingPropertyLaws(overEvery: every(numbers, make), options: options)
            }
        }
    }

    /// Whether an invariant rejects any of the states `make` makes. The kit has no walk for it.
    static func falsifiability<Invariant: InteractionInvariant & Sendable>(
        of _: Invariant.Type,
        _ make: @escaping @Sendable (Int) -> Invariant.State
    ) -> Self where Invariant.State: Sendable {
        .fromNumbers { inputs, options, _ in
            guard case let .drawn(numbers) = inputs else {
                throw StepFailure("The kit tries an invariant on random states only.")
            }
            return try await checkInvariantIsFalsifiable(
                for: Invariant.self, using: drawn(numbers, make), options: options
            )
        }
    }

    private static func drawn<Value>(
        _ numbers: ClosedRange<Int>,
        _ make: @escaping @Sendable (Int) -> Value
    ) -> Generator<Value, some SendableSequenceType> {
        Gen<Int>.int(in: numbers).map(make)
    }

    /// `Semigroup` and `Ring` inherit no laws, so their checks can't leave any out.
    private static func requireNothingInherited(by name: String, _ laws: LawSelection) throws {
        guard laws == .all else {
            throw StepFailure("\(name) inherits no laws, so there are none to leave out.")
        }
    }
}
