import PropertyBased
import PropertyLawKit

/// Equatable's laws on a feature's type, looking for a smaller number that fails once one has. Each is named
/// `Equatable of <type>`.
enum ShrinkingChecks {
    typealias Check = @Sendable (ClosedRange<Int>, LawCheckOptions) async throws -> [CheckResult]

    static let all: [String: Check] = [
        "Equatable of StockCount": { numbers, options in
            try await checkEquatablePropertyLaws(
                using: Gen<Int>.int(in: numbers).map(StockCount.init(units:)),
                options: options
            ) { value in
                value.units.shrink(towards: 0).map(StockCount.init(units:))
            }
        },
        "Equatable of RoomTemperature": { numbers, options in
            try await checkEquatablePropertyLaws(
                using: Gen<Int>.int(in: numbers).map(RoomTemperature.init(degrees:)),
                options: options
            ) { value in
                value.degrees.shrink(towards: 0).map(RoomTemperature.init(degrees:))
            }
        },
    ]
}
