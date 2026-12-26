import Foundation
import PropertyLawKit
import PropertyLawMinimalTypes
import Testing

/// What each type here does with its encoder. `JSONEncoder` decides which of them may be encoded.
@Suite("The .minimal codec and a value that writes nothing")
struct WritingNothingTests {

    /// Writes nothing, and never asks for a container.
    private struct Silent: Codable, Equatable {
        init() { /* It has no fields. */ }
        init(from _: any Decoder) throws { /* It reads nothing. */ }
        func encode(to _: any Encoder) throws { /* It writes nothing. */ }
    }

    private struct UnusedContainer: Encodable {
        func encode(to encoder: any Encoder) throws { _ = encoder.singleValueContainer() }
    }

    /// Hands its own encoder on.
    private struct Forwarding<Value: Encodable>: Encodable {
        let value: Value

        func encode(to encoder: any Encoder) throws { try value.encode(to: encoder) }
    }

    /// Encodes its value in a single-value container.
    private struct Wrapping<Value: Codable & Equatable>: Codable, Equatable {
        let value: Value

        init(value: Value) { self.value = value }

        init(from decoder: any Decoder) throws {
            value = try decoder.singleValueContainer().decode(Value.self)
        }

        func encode(to encoder: any Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(value)
        }
    }

    private struct NoFields: Codable, Equatable {}

    private enum Key: String, CodingKey { case id }

    /// Asks for a container and then throws.
    private struct Unfinished: Encodable {
        func encode(to encoder: any Encoder) throws {
            _ = encoder.container(keyedBy: Key.self)
            throw CancellationError()
        }
    }

    /// Goes on when its value throws.
    private struct Tolerant: Encodable {
        func encode(to encoder: any Encoder) throws {
            var container = encoder.singleValueContainer()
            try? container.encode(Unfinished())
        }
    }

    private func expectRefusal(_ value: some Encodable, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(throws: EncodingError.self, "JSONEncoder", sourceLocation: sourceLocation) {
            try JSONEncoder().encode(value)
        }
        #expect(throws: EncodingError.self, "MinimalEncoder", sourceLocation: sourceLocation) {
            try MinimalEncoder.encode(value)
        }
    }

    @Test("a whole value that writes nothing is refused, as in JSONEncoder")
    func refused() {
        expectRefusal(Silent())
        expectRefusal(UnusedContainer())
        expectRefusal(Forwarding(value: Silent()))
        expectRefusal(Forwarding(value: UnusedContainer()))
    }

    @Test("a value that writes nothing inside another is an empty dictionary")
    func allowedInside() throws {
        try expectRoundTrip([Silent()], as: .array([.dictionary([:])]))
        try expectRoundTrip(["key": Silent()], as: .dictionary(["key": .dictionary([:])]))
        try expectRoundTrip(Wrapping(value: Silent()), as: .dictionary([:]))
        try expectRoundTrip(Wrapping(value: Wrapping(value: Silent())), as: .dictionary([:]))
    }

    @Test("an empty container or a null is something written")
    func emptyIsWritten() throws {
        try expectRoundTrip(NoFields(), as: .dictionary([:]))
        try expectRoundTrip([Int](), as: .array([]))
        try expectRoundTrip(Int?.none, as: .null)
        try expectRoundTrip(Wrapping(value: Int?.none), as: .null)
    }

    /// `JSONEncoder` does the same from swift-foundation 6.1 on. Before that it refuses this type, so the
    /// test doesn't ask it.
    @Test("what a single value wrote before it threw is kept")
    func keptAfterAnError() throws {
        #expect(try MinimalEncoder.encode(Tolerant()) == .dictionary([:]))
    }

    @Test("the Codable check fails for a type that writes nothing, with either codec")
    func codableCheckFails() async {
        for codec in [CodableCodec<Silent>.json, .minimal] {
            let violation = await #expect(throws: PropertyLawViolation.self) {
                try await checkCodablePropertyLaws(
                    for: Silent.self,
                    using: Gen.always(Silent()),
                    config: .init(codec: codec),
                    options: LawCheckOptions(budget: .sanity, enforcement: .strict)
                )
            }
            let report = violation.map(String.init(describing:)) ?? ""
            #expect(report.contains("did not encode any values"), "\(codec.identifier): \(report)")
        }
    }
}
