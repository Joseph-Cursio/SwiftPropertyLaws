import PropertyBased
import PropertyLawKit

/// Checks on types of the standard library, each named `<protocol> of <type>`.
enum StandardChecks {
    typealias Check = @Sendable (LawCheckOptions, LawSelection) async throws -> [CheckResult]

    private static var integers: Generator<Int, Shrink.Integer<Int>> { Gen<Int>.int(in: -100 ... 100) }
    private static var arrays: Generator<[Int], some SendableSequenceType> { integers.array(of: 0 ... 6) }

    static let all = comparing.merging(collections) { first, _ in first }.merging(numbers) { first, _ in first }

    private static let comparing: [String: Check] = [
        "Hashable of Int": {
            try await checkHashablePropertyLaws(using: integers, options: $0, laws: $1)
        },
        "Comparable of Int": {
            try await checkComparablePropertyLaws(using: integers, options: $0, laws: $1)
        },
        "Strideable of Int": {
            try await checkStrideablePropertyLaws(using: integers, strideGenerator: integers, options: $0, laws: $1)
        },
    ]

    private static let collections: [String: Check] = [
        "Sequence of [Int]": {
            try await checkSequencePropertyLaws(using: arrays, options: $0, laws: $1)
        },
        "Collection of [Int]": {
            try await checkCollectionPropertyLaws(using: arrays, options: $0, laws: $1)
        },
        "RandomAccessCollection of [Int]": {
            try await checkRandomAccessCollectionPropertyLaws(using: arrays, options: $0, laws: $1)
        },
    ]

    private static let numbers: [String: Check] = [
        "SignedInteger of Int": {
            try await checkSignedIntegerPropertyLaws(using: integers, options: $0, laws: $1)
        },
        "FixedWidthInteger of Int": {
            try await checkFixedWidthIntegerPropertyLaws(using: integers, options: $0, laws: $1)
        },
    ]
}
