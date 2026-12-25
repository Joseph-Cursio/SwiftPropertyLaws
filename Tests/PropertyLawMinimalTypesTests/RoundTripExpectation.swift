import Foundation
import PropertyLawMinimalTypes
import Testing

/// Expects `value` to encode as `expected` and to come back from it. It also goes
/// through JSON, which shows that the type itself is correct.
func expectRoundTrip<T: Codable & Equatable>(
    _ value: T,
    as expected: MinimalCodableValue,
    sourceLocation: SourceLocation = #_sourceLocation
) throws {
    let json = try JSONDecoder().decode(T.self, from: JSONEncoder().encode(value))
    #expect(json == value, "the type itself is wrong", sourceLocation: sourceLocation)
    #expect(try MinimalEncoder.encode(value) == expected, sourceLocation: sourceLocation)
    #expect(try MinimalDecoder.decode(T.self, from: expected) == value, sourceLocation: sourceLocation)
}
