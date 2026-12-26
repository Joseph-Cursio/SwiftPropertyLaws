import Foundation
import PropertyBased
@testable import PropertyLawKit
import Testing

// MARK: - Fixtures

private struct Delivery: Codable, Equatable, Sendable {
    static let halfSecond = Self(at: Date(timeIntervalSince1970: 0.5), tags: Set(1 ... 50))
    static let wholeSecond = Self(at: Date(timeIntervalSince1970: 0), tags: Set(1 ... 50))

    let at: Date
    let tags: Set<Int>
}

/// Equal whatever its capitals, and prints them.
private struct TeaName: Equatable, CustomStringConvertible {
    let description: String

    init(_ name: String) {
        description = name
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.description.lowercased() == rhs.description.lowercased()
    }
}

private struct Label {
    let text: String
}

private class Parcel: Equatable {
    let weight: Int

    init(weight: Int) {
        self.weight = weight
    }

    static func == (lhs: Parcel, rhs: Parcel) -> Bool {
        lhs.weight == rhs.weight
    }
}

private final class GiftParcel: Parcel {}

/// An object that is equal to itself though it may hold a NaN.
private class Readings: Equatable, CustomStringConvertible {
    let values: [Double]

    var description: String {
        "\(values)"
    }

    init(_ values: [Double]) {
        self.values = values
    }

    static func == (lhs: Readings, rhs: Readings) -> Bool {
        lhs.values == rhs.values
    }
}

private final class NamedReadings: Readings {}

/// Equal only to itself. Its own `Mirror` doesn't say that it is a class.
private final class Knot: Equatable, CustomReflectable {
    var other: Knot?

    var customMirror: Mirror {
        Mirror(self, children: ["other": other as Any])
    }

    static func == (lhs: Knot, rhs: Knot) -> Bool {
        lhs === rhs
    }
}

/// How `.partial(fields:)` and the near-misses compare one field (issue #181).
struct FieldComparisonTests {
    private static let halfSecond = Date(timeIntervalSince1970: 0.5)
    private static let wholeSecond = Date(timeIntervalSince1970: 0)

    private func isSame(_ original: Any, _ restored: Any) -> Bool {
        FieldComparison(original: original, restored: restored).isSame
    }

    // MARK: One field

    @Test func aLossTheTextDoesNotShowIsAChange() {
        #expect("\(Self.halfSecond)" == "\(Self.wholeSecond)")
        #expect(isSame(Self.halfSecond, Self.halfSecond))
        #expect(!isSame(Self.halfSecond, Self.wholeSecond))
        #expect(!isSame([Self.halfSecond], [Self.wholeSecond]))
        #expect(!isSame(Optional(Self.halfSecond) as Any, Optional(Self.wholeSecond) as Any))
    }

    @Test func nilIsTheSameAsNilOnly() {
        let missing = Date?.none as Any
        #expect(isSame(missing, missing))
        #expect(!isSame(missing, Optional(Self.halfSecond) as Any))
        #expect(!isSame(Optional(Self.halfSecond) as Any, missing))
    }

    @Test func equalFieldsThatPrintDifferentlyAreTheSame() {
        #expect(isSame(TeaName("Assam"), TeaName("ASSAM")))
        #expect(!isSame(TeaName("Assam"), TeaName("Ceylon")))
    }

    /// `==` alone would report every NaN that came back unchanged.
    @Test func aNaNIsTheSameAsANaNOnly() {
        #expect(isSame(Double.nan, Double.nan))
        #expect(isSame([1, Double.nan], [1, Double.nan]))
        #expect(!isSame(Double.nan, 1.0))
        #expect(!isSame(1.0, Double.nan))
        #expect(!isSame([1, Double.nan], [2, Double.nan]))
        #expect(isSame(["low": [Double.nan]], ["low": [Double.nan]]))
        #expect(isSame(Readings([1, .nan]), Readings([1, .nan])))
        #expect(isSame(NamedReadings([1, .nan]), NamedReadings([1, .nan])))
        #expect(!isSame(Readings([1, .nan]), Readings([2, .nan])))
    }

    @Test func aFieldWithoutAnEqualityIsComparedByItsText() {
        #expect(isSame(Label(text: "tea"), Label(text: "tea")))
        #expect(!isSame(Label(text: "tea"), Label(text: "cake")))
        #expect(!isSame(1, "one"))
    }

    /// A subclass can be read as its superclass but not the reverse, so one of
    /// the two orders needs the comparison turned round.
    @Test func aSubclassIsComparedAsItsSuperclass() {
        #expect(isSame(Parcel(weight: 2), GiftParcel(weight: 2)))
        #expect(isSame(GiftParcel(weight: 2), Parcel(weight: 2)))
        #expect(!isSame(GiftParcel(weight: 2), Parcel(weight: 3)))
    }

    /// Looking for a NaN inside them would never end.
    @Test func objectsThatHoldEachOtherAreCompared() {
        let (first, second) = (Knot(), Knot())
        (first.other, second.other) = (second, first)
        #expect(isSame(first, first))
        #expect(!isSame(first, second))
        (first.other, second.other) = (nil, nil)
    }

    @Test func theDifferenceSaysWhenBothPrintTheSame() {
        #expect(FieldComparison(original: 1, restored: 2).difference(separator: " vs ") == #""1" vs "2""#)
        let hidden = FieldComparison(original: Self.halfSecond, restored: Self.wholeSecond)
        let date = #""1970-01-01 00:00:00 +0000""#
        #expect(
            hidden.difference(separator: " → ")
                == "\(date) → \(date) (they print the same, but are not equal)"
        )
    }

    // MARK: The Codable check

    @Test func partialReportsAListedDateThatLostItsFraction() async throws {
        let result = try await check(Delivery.halfSecond, mode: .partial(fields: [\.at]))
        guard case let .failed(counterexample) = result.outcome else {
            Issue.record("expected a failure, got \(result.outcome)")
            return
        }
        #expect(counterexample.contains(#"at differs: "1970-01-01 00:00:00 +0000" vs "1970"#))
        #expect(counterexample.contains("they print the same, but are not equal"))
    }

    @Test func partialPassesAnUnchangedSet() async throws {
        let result = try await check(Delivery.wholeSecond, mode: .partial(fields: [\.tags]))
        #expect(result.outcome == .passed)
        #expect(result.nearMisses?.isEmpty == true)
    }

    /// The date is changed and the set isn't, so only the date is listed.
    @Test func aNearMissIsAFieldThatChanged() async throws {
        let result = try await check(Delivery.halfSecond, mode: .semantic { $0.tags == $1.tags })
        #expect(result.outcome == .passed)
        let nearMisses = try #require(result.nearMisses)
        #expect(!nearMisses.isEmpty)
        #expect(nearMisses.allSatisfy { $0.hasPrefix("field at: ") && $0.contains("they print the same") })
    }

    @Test func anUnchangedSetOrDictionaryHasNoNearMiss() async throws {
        let numbers = Set(1 ... 50)
        let set = try await check(numbers, mode: .semantic { $0 == $1 })
        #expect(set.nearMisses?.isEmpty == true)
        let squares = Dictionary(uniqueKeysWithValues: numbers.map { ($0, $0 * $0) })
        let dictionary = try await check(squares, mode: .semantic { $0 == $1 })
        #expect(dictionary.nearMisses?.isEmpty == true)
    }

    @Test func aChangedSetHasANearMiss() async throws {
        let dates: Set = [Date(timeIntervalSince1970: 0.5)]
        let result = try await check(dates, mode: .semantic { $0.count == $1.count })
        #expect(result.outcome == .passed)
        #expect(result.nearMisses?.isEmpty == false)
    }

    private func check<Value: Codable & Equatable & Sendable>(
        _ value: Value,
        mode: CodableRoundTripMode<Value>
    ) async throws -> CheckResult {
        var results: [CheckResult] = []
        _ = try await recordedWarnings {
            results = try await checkCodablePropertyLaws(
                for: Value.self,
                using: Gen.always(value),
                config: CodableLawConfig(mode: mode, codec: .wholeSeconds),
                options: LawCheckOptions(budget: .sanity)
            )
        }
        return try #require(results.first)
    }
}

private extension CodableCodec where T: Codable {
    /// ISO 8601 dates have no fraction of a second.
    static var wholeSeconds: Self {
        Self(
            identifier: "JSON(whole seconds)",
            encode: { value in
                let encoder = JSONEncoder()
                encoder.dateEncodingStrategy = .iso8601
                return try encoder.encode(value)
            },
            decode: { data in
                let decoder = JSONDecoder()
                decoder.dateDecodingStrategy = .iso8601
                return try decoder.decode(T.self, from: data)
            }
        )
    }
}
