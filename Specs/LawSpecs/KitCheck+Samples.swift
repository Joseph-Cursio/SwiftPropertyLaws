import Gherkin
import PropertyBased
import PropertyLawKit

/// Checks of the values a type shows as its `samples`.
extension KitCheck {
    static func hashable<Value: Hashable & Sampled>(samplesOf _: Value.Type) -> Self {
        .ownValues { try await checkHashablePropertyLaws(overEvery: Value.walked, options: $0, laws: $1) }
    }

    static func identifiable<Value: Identifiable & Sampled>(samplesOf _: Value.Type) -> Self where Value.ID: Sendable {
        .ownValues { options, _ in try await checkIdentifiablePropertyLaws(using: Value.drawn, options: options) }
    }

    static func rawRepresentable<Value: RawRepresentable & Equatable & Sampled>(samplesOf _: Value.Type) -> Self {
        .ownValues { options, _ in try await checkRawRepresentablePropertyLaws(using: Value.drawn, options: options) }
    }

    static func losslessString<Value: LosslessStringConvertible & Equatable & Sampled>(
        samplesOf _: Value.Type
    ) -> Self {
        .ownValues { options, _ in
            try await checkLosslessStringConvertiblePropertyLaws(using: Value.drawn, options: options)
        }
    }

    static func caseIterable<Value: CaseIterable & Hashable & Sampled>(samplesOf _: Value.Type) -> Self {
        .ownValues { options, _ in try await checkCaseIterablePropertyLaws(using: Value.drawn, options: options) }
    }

    static func sequence<Value: Sequence & Sampled>(samplesOf _: Value.Type) -> Self
    where Value.Element: Equatable & Sendable {
        .ownValues { try await checkSequencePropertyLaws(using: Value.drawn, options: $0, laws: $1) }
    }

    static func collection<Value: Collection & Sampled>(samplesOf _: Value.Type) -> Self
    where Value.Element: Equatable & Sendable {
        .ownValues { try await checkCollectionPropertyLaws(using: Value.drawn, options: $0, laws: $1) }
    }

    static func bidirectionalCollection<Value: BidirectionalCollection & Sampled>(samplesOf _: Value.Type) -> Self
    where Value.Element: Equatable & Sendable {
        .ownValues { try await checkBidirectionalCollectionPropertyLaws(using: Value.drawn, options: $0, laws: $1) }
    }

    static func rangeReplaceableCollection<Value: RangeReplaceableCollection & Sampled>(
        samplesOf _: Value.Type
    ) -> Self where Value.Element: Equatable & Sendable {
        .ownValues { try await checkRangeReplaceableCollectionPropertyLaws(using: Value.drawn, options: $0, laws: $1) }
    }

    static func setAlgebra<Value: SetAlgebra & Sampled>(samplesOf _: Value.Type) -> Self {
        .ownValues { options, _ in try await checkSetAlgebraPropertyLaws(using: Value.drawn, options: options) }
    }

    /// AdditiveArithmetic's laws on the values `make` makes. The kit has no way to walk them, so `every` only fails.
    static func additiveArithmetic<Value: AdditiveArithmetic & Sendable>(
        _ make: @escaping @Sendable (Int) -> Value
    ) -> Self {
        .fromNumbers { inputs, options, _ in
            switch inputs {
            case let .drawn(numbers):
                return try await checkAdditiveArithmeticPropertyLaws(
                    using: Gen<Int>.int(in: numbers).map(make), options: options
                )

            case .every:
                throw StepFailure("The AdditiveArithmetic laws only take random values here.")
            }
        }
    }
}
