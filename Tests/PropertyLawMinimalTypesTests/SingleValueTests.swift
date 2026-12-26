import PropertyLawKit
import PropertyLawMinimalTypes
import Testing

/// A single value that comes after something else on the same encoder. `Encoder` doesn't allow it, and
/// what `JSONEncoder` does then depends on its version: the first of them stops the process. So these
/// types don't go through it.
@Suite("The minimal encoder and a single value after something else")
struct SingleValueTests {

    private enum Key: String, CodingKey { case id, name }

    private struct Name: Codable, Equatable {
        let name: String
    }

    /// Encodes with a closure.
    private struct Writer: Encodable {
        let write: (any Encoder) throws -> Void

        func encode(to encoder: any Encoder) throws { try write(encoder) }
    }

    /// Puts the fields of `name` beside its own, in the way that isn't allowed.
    private struct Flat: Codable, Equatable {
        let id: Int
        let name: Name

        init(id: Int, name: Name) {
            self.id = id
            self.name = name
        }

        init(from decoder: any Decoder) throws {
            id = try decoder.container(keyedBy: Key.self).decode(Int.self, forKey: .id)
            name = try Name(from: decoder)
        }

        func encode(to encoder: any Encoder) throws {
            var container = encoder.container(keyedBy: Key.self)
            try container.encode(id, forKey: .id)
            var single = encoder.singleValueContainer()
            try single.encode(name)
        }
    }

    /// The same fields, in the way the error suggests.
    private struct Corrected: Codable, Equatable {
        let flat: Flat

        init(flat: Flat) { self.flat = flat }

        init(from decoder: any Decoder) throws { flat = try Flat(from: decoder) }

        func encode(to encoder: any Encoder) throws {
            var container = encoder.container(keyedBy: Key.self)
            try container.encode(flat.id, forKey: .id)
            try flat.name.encode(to: encoder)
        }
    }

    private func expectRefusal(
        sourceLocation: SourceLocation = #_sourceLocation,
        of write: @escaping (any Encoder) throws -> Void
    ) {
        let error = #expect(throws: EncodingError.self, sourceLocation: sourceLocation) {
            try MinimalEncoder.encode(Writer(write: write))
        }
        // The context's own text: before Swift 6.3, printing the error escapes the apostrophe.
        guard case let .invalidValue(_, context)? = error else {
            Issue.record("Not an invalid value: \(String(describing: error))", sourceLocation: sourceLocation)
            return
        }
        #expect(context.debugDescription.contains("can't follow"), sourceLocation: sourceLocation)
    }

    @Test("a single value can't follow a container")
    func afterAContainer() {
        expectRefusal { encoder in
            var container = encoder.container(keyedBy: Key.self)
            try container.encode(1, forKey: .id)
            var single = encoder.singleValueContainer()
            try single.encode(Name(name: "a"))
        }
        expectRefusal { encoder in
            var container = encoder.unkeyedContainer()
            try container.encode(1)
            var single = encoder.singleValueContainer()
            try single.encode(2)
        }
        expectRefusal { encoder in
            _ = encoder.container(keyedBy: Key.self)
            var single = encoder.singleValueContainer()
            try single.encodeNil()
        }
    }

    @Test("a single value can't follow another")
    func afterASingleValue() {
        expectRefusal { encoder in
            var single = encoder.singleValueContainer()
            try single.encode(Name(name: "a"))
            try single.encode(Name(name: "b"))
        }
        expectRefusal { encoder in
            var single = encoder.singleValueContainer()
            try single.encode(1)
            try single.encode(2)
        }
        expectRefusal { encoder in
            var single = encoder.singleValueContainer()
            try single.encodeNil()
            try single.encode(2)
        }
    }

    /// A type that tries one value and falls back on another.
    private func fallback(from first: Writer) -> Writer {
        Writer { encoder in
            var single = encoder.singleValueContainer()
            do { try single.encode(first) } catch { try single.encode("none") }
        }
    }

    @Test("a single value may follow one that threw before it wrote anything")
    func afterAnError() throws {
        let value = fallback(from: Writer { _ in throw CancellationError() })
        #expect(try MinimalEncoder.encode(value) == .string("none"))
    }

    /// `JSONEncoder` loses the second value, mixes the two, or stops the process, from swift-foundation
    /// 6.1 on.
    @Test("a single value can't follow one that wrote something and then threw")
    func afterAnUnfinishedValue() {
        expectRefusal { encoder in
            let unfinished = Writer { encoder in
                var container = encoder.container(keyedBy: Key.self)
                try container.encode(1, forKey: .id)
                throw CancellationError()
            }
            try fallback(from: unfinished).encode(to: encoder)
        }
        expectRefusal { encoder in
            let unfinished = Writer { encoder in
                var single = encoder.singleValueContainer()
                try single.encode(1)
                throw CancellationError()
            }
            try fallback(from: unfinished).encode(to: encoder)
        }
    }

    @Test("the Codable check says what is wrong with the type")
    func codableCheckReports() async {
        let flat = Flat(id: 1, name: Name(name: "a"))
        let violation = await #expect(throws: PropertyLawViolation.self) {
            try await checkCodablePropertyLaws(
                for: Flat.self,
                using: Gen.always(flat),
                config: .init(codec: .minimal),
                options: LawCheckOptions(budget: .sanity, enforcement: .strict)
            )
        }
        let report = violation.map(String.init(describing:)) ?? ""
        #expect(report.contains("its encode(to:) with the encoder"), "\(report)")
    }

    @Test("the correction that the error suggests works")
    func correction() throws {
        try expectRoundTrip(
            Corrected(flat: Flat(id: 1, name: Name(name: "a"))),
            as: .dictionary(["id": .int(1), "name": .string("a")])
        )
    }
}
