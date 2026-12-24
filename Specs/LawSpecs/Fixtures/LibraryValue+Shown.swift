import PropertyBased
import PropertyLawKit

let sensorReadings: [Double] = [0, 1.5, .nan]

let customerNumbers = 0 ..< 150_000

let clipboardText = "\ra\n"

let measuredLengths = [0.1, 0.2, 0.3]

let measuredWeights = [0, 0.1, -2.5, .infinity, .nan]

let productNames = ["Tea", "Crème brûlée", ""]

/// The values of standard library types the features show.
extension LibraryValue {
    static let file = #filePath

    static let all = [readings, numbers, text, lengths, weights, names]

    private static let readings = Self(
        name: "sensorReadings",
        checks: [
            "Collection": { try await checkCollectionPropertyLaws(using: Gen.always(sensorReadings), options: $0) },
        ],
        floatChecks: [
            "Collection": { options in
                try await checkCollectionPropertyLaws(
                    using: Gen.always(sensorReadings), elementSameResult: floatSameResult, options: options
                )
            },
        ],
        elementChecks: [
            "Comparable": { try await checkComparablePropertyLaws(overEvery: walked(sensorReadings), options: $0) },
        ]
    )

    private static let numbers = Self(
        name: "customerNumbers",
        checks: [
            "Collection": { try await checkCollectionPropertyLaws(using: Gen.always(customerNumbers), options: $0) },
        ]
    )

    private static let text = Self(
        name: "clipboardText",
        checks: [
            "RangeReplaceableCollection": { options in
                try await checkRangeReplaceableCollectionPropertyLaws(
                    using: Gen.always(clipboardText), options: options
                )
            },
        ]
    )

    private static let lengths = Self(
        name: "measuredLengths",
        elementChecks: [
            "AdditiveArithmetic": { options in
                try await checkAdditiveArithmeticPropertyLaws(using: drawn(measuredLengths), options: options)
            },
        ]
    )

    private static let weights = Self(
        name: "measuredWeights",
        elementChecks: [
            "FloatingPoint": { options in
                try await checkFloatingPointPropertyLaws(using: drawn(measuredWeights), options: options)
            },
            "BinaryFloatingPoint": { options in
                try await checkBinaryFloatingPointPropertyLaws(using: drawn(measuredWeights), options: options)
            },
        ]
    )

    private static let names = Self(
        name: "productNames",
        elementChecks: [
            "StringProtocol": { try await checkStringProtocolPropertyLaws(using: drawn(productNames), options: $0) },
        ]
    )

    private static func walked<Value: Sendable>(_ values: [Value]) -> Enumeration<Value> {
        Every.elements("value", in: values)
    }

    private static func drawn<Value: Sendable>(_ values: [Value]) -> Generator<Value, Shrink.Integer<Int>> {
        walked(values).generator
    }
}
