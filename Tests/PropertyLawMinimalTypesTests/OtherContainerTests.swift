import PropertyLawMinimalTypes
import Testing

/// A container that comes after something of another kind on the same encoder. `JSONEncoder` stops the
/// process there, so these types don't go through it.
@Suite("The minimal encoder and a container of another kind")
struct OtherContainerTests {

    private enum Key: String, CodingKey { case id, name }

    /// Encodes with a closure.
    private struct Writer: Encodable, Sendable {
        let write: @Sendable (any Encoder) throws -> Void

        func encode(to encoder: any Encoder) throws { try write(encoder) }
    }

    /// Writes a number, and then a keyed container.
    private static let numberThenKey = Writer { encoder in
        var single = encoder.singleValueContainer()
        try single.encode(5)
        var container = encoder.container(keyedBy: Key.self)
        try container.encode(1, forKey: .id)
    }

    /// `path` is where the container was asked for.
    private func expectRefusal(
        _ text: String,
        at path: [String] = [],
        sourceLocation: SourceLocation = #_sourceLocation,
        of write: @escaping @Sendable (any Encoder) throws -> Void
    ) {
        let error = #expect(throws: EncodingError.self, sourceLocation: sourceLocation) {
            try MinimalEncoder.encode(Writer(write: write))
        }
        // The context's own text: before Swift 6.3, printing the error escapes the apostrophe.
        guard case let .invalidValue(_, context)? = error else {
            Issue.record("Not an invalid value: \(String(describing: error))", sourceLocation: sourceLocation)
            return
        }
        #expect(context.debugDescription.contains(text), sourceLocation: sourceLocation)
        #expect(context.codingPath.map(\.stringValue) == path, sourceLocation: sourceLocation)
    }

    @Test("a container can't follow a number, a string or a null")
    func containerAfterASingleValue() {
        expectRefusal("A keyed container can't follow") { try Self.numberThenKey.encode(to: $0) }
        expectRefusal("An unkeyed container can't follow") { encoder in
            var single = encoder.singleValueContainer()
            try single.encode("a")
            _ = encoder.unkeyedContainer()
        }
        expectRefusal("A keyed container can't follow") { encoder in
            var single = encoder.singleValueContainer()
            try single.encodeNil()
            _ = encoder.container(keyedBy: Key.self)
        }
    }

    /// The first container is written to again, which must not stop the test run.
    @Test("a keyed container and an unkeyed one can't share an encoder")
    func ofTheOtherKind() {
        expectRefusal("An unkeyed container can't follow") { encoder in
            var keyed = encoder.container(keyedBy: Key.self)
            var unkeyed = encoder.unkeyedContainer()
            try unkeyed.encode(2)
            try keyed.encode(1, forKey: .id)
        }
        expectRefusal("A keyed container can't follow") { encoder in
            var unkeyed = encoder.unkeyedContainer()
            var keyed = encoder.container(keyedBy: Key.self)
            try keyed.encode(1, forKey: .id)
            try unkeyed.encode(2)
        }
    }

    /// Where a value can stand inside another.
    private enum Place: String, CaseIterable, Sendable {
        case keyed, unkeyed, single, superEncoder, unkeyedSuperEncoder

        var path: [String] {
            switch self {
            case .keyed: ["name"]
            case .superEncoder: ["super"]
            case .unkeyed, .single, .unkeyedSuperEncoder: []
            }
        }

        func encode(_ value: Writer, to encoder: any Encoder) throws {
            switch self {
            case .keyed:
                var container = encoder.container(keyedBy: Key.self)
                try container.encode(value, forKey: .name)

            case .unkeyed:
                var container = encoder.unkeyedContainer()
                try container.encode(value)

            case .single:
                var container = encoder.singleValueContainer()
                try container.encode(value)

            case .superEncoder:
                var container = encoder.container(keyedBy: Key.self)
                try value.encode(to: container.superEncoder())

            case .unkeyedSuperEncoder:
                var container = encoder.unkeyedContainer()
                try value.encode(to: container.superEncoder())
            }
        }
    }

    @Test("a value inside another is refused too", arguments: Place.allCases)
    private func insideAnother(place: Place) {
        expectRefusal("A keyed container can't follow", at: place.path) { encoder in
            try place.encode(Self.numberThenKey, to: encoder)
        }
    }

    @Test("a type that ignores errors is refused all the same", arguments: Place.allCases)
    private func ignoringErrors(place: Place) {
        expectRefusal("A keyed container can't follow", at: place.path) { encoder in
            var single = encoder.singleValueContainer()
            try? single.encode([Writer { try? place.encode(Self.numberThenKey, to: $0) }])
        }
    }

    @Test("writing over what was refused doesn't hide it, or stop the test run")
    func writingOverIt() {
        expectRefusal("A keyed container can't follow", at: ["name"]) { encoder in
            var container = encoder.container(keyedBy: Key.self)
            try Self.numberThenKey.encode(to: container.superEncoder(forKey: .name))
            try container.encode(1, forKey: .name)
        }
        expectRefusal("A keyed container can't follow", at: ["name"]) { encoder in
            var container = encoder.container(keyedBy: Key.self)
            try Self.numberThenKey.encode(to: container.superEncoder(forKey: .name))
            var nested = container.nestedContainer(keyedBy: Key.self, forKey: .name)
            try nested.encode(1, forKey: .id)
            var list = container.nestedUnkeyedContainer(forKey: .name)
            try list.encode(1)
        }
    }

    /// Which value the error names. The whole value may be long, and its text says nothing about where
    /// the cause is.
    private func refusedValue(
        encoding value: some Encodable, sourceLocation: SourceLocation = #_sourceLocation
    ) -> Any? {
        let error = #expect(throws: EncodingError.self, sourceLocation: sourceLocation) {
            try MinimalEncoder.encode(value)
        }
        guard case let .invalidValue(value, _)? = error else { return nil }
        return value
    }

    @Test("the error names the innermost value, also when that value throws one of its own", arguments: [false, true])
    func innermostValue(isThrowing: Bool) {
        struct Inner: Encodable {
            let isThrowing: Bool

            func encode(to encoder: any Encoder) throws {
                var container = encoder.container(keyedBy: Key.self)
                try OtherContainerTests.numberThenKey.encode(to: container.superEncoder())
                if isThrowing { throw CancellationError() }
            }
        }
        struct Outer: Encodable {
            let isThrowing: Bool

            func encode(to encoder: any Encoder) throws {
                var container = encoder.unkeyedContainer()
                try? container.encode(Inner(isThrowing: isThrowing))
                try container.encode(["later"])
            }
        }
        struct Wrapper: Encodable {
            let isThrowing: Bool

            func encode(to encoder: any Encoder) throws {
                var single = encoder.singleValueContainer()
                try? single.encode(Inner(isThrowing: isThrowing))
            }
        }
        #expect(refusedValue(encoding: Outer(isThrowing: isThrowing)) is Inner)
        #expect(refusedValue(encoding: Wrapper(isThrowing: isThrowing)) is Inner)
    }

    @Test("the error doesn't blame a value that was encoded after the refusal")
    func valueEncodedLater() {
        struct Fields: Encodable { let count = 1 }
        struct Single: Encodable {
            func encode(to encoder: any Encoder) throws {
                var single = encoder.singleValueContainer()
                try single.encode(Fields())
            }
        }
        struct Refused<Later: Encodable>: Encodable {
            let later: Later

            func encode(to encoder: any Encoder) throws {
                var single = encoder.singleValueContainer()
                try single.encode(5)
                var container = encoder.container(keyedBy: Key.self)
                try later.encode(to: container.superEncoder())
                try container.encode(later, forKey: .id)
            }
        }
        #expect(refusedValue(encoding: [Refused(later: Fields())]) is Refused<Fields>)
        #expect(refusedValue(encoding: [Refused(later: Single())]) is Refused<Single>)
    }

    @Test("a refusal is reported and not the error that the type throws after it")
    func anErrorOfItsOwnLater() {
        expectRefusal("A keyed container can't follow") { encoder in
            try Self.numberThenKey.encode(to: encoder)
            throw CancellationError()
        }
        expectRefusal("A keyed container can't follow") { encoder in
            var container = encoder.unkeyedContainer()
            try container.encode(Self.numberThenKey)
            throw CancellationError()
        }
    }

    /// The array had asked for its container before its element threw. `JSONEncoder` stops the process
    /// here, except in swift-foundation 6.0, which forgets the array.
    @Test("a container can't take the place of a value that wrote something and then threw")
    func afterAnErrorOfItsOwn() {
        expectRefusal("A keyed container can't follow") { encoder in
            var single = encoder.singleValueContainer()
            try? single.encode([Writer { _ in throw CancellationError() }])
            var container = encoder.container(keyedBy: Key.self)
            try container.encode("fallback", forKey: .name)
        }
    }

    /// As in a class whose superclass encodes itself first.
    @Test("a container may follow another of its own kind, or a value that wrote one")
    func ofTheSameKind() throws {
        let keyed = Writer { encoder in
            var single = encoder.singleValueContainer()
            try single.encode(["name": 2])
            var container = encoder.container(keyedBy: Key.self)
            try container.encode(1, forKey: .id)
        }
        #expect(try MinimalEncoder.encode(keyed) == .dictionary(["id": .int(1), "name": .int(2)]))
        let unkeyed = Writer { encoder in
            var first = encoder.unkeyedContainer()
            try first.encode(1)
            var second = encoder.unkeyedContainer()
            try second.encode(2)
        }
        #expect(try MinimalEncoder.encode(unkeyed) == .array([.int(1), .int(2)]))
    }
}
