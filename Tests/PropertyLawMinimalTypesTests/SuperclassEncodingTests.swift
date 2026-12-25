import PropertyLawMinimalTypes
import Testing

enum SuperPlacement: CaseIterable {
    case defaultKey, givenKey, array, sameEncoder
}

private enum SuperKeys: String, CodingKey {
    case `super`
}

private class Animal: Codable, Equatable {
    let name: String

    init(name: String) { self.name = name }

    static func == (lhs: Animal, rhs: Animal) -> Bool { lhs.fields == rhs.fields }

    var fields: [String] { [name] }
}

private class Dog: Animal {
    enum Keys: String, CodingKey { case breed, animal }

    let breed: String

    override var fields: [String] { [name, breed] }

    init(name: String, breed: String) {
        self.breed = breed
        super.init(name: name)
    }

    init(breed: String, superclassFrom decoder: any Decoder) throws {
        self.breed = breed
        try super.init(from: decoder)
    }

    required init(from decoder: any Decoder) throws {
        breed = try decoder.container(keyedBy: Keys.self).decode(String.self, forKey: .breed)
        try super.init(from: decoder)
    }

    /// The superclass's part alone, for a subclass to put where it wants.
    func encodeAnimal(to encoder: any Encoder) throws { try super.encode(to: encoder) }
}

private final class DefaultKeyDog: Dog {
    override init(name: String, breed: String) { super.init(name: name, breed: breed) }

    required init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: Keys.self)
        try super.init(breed: container.decode(String.self, forKey: .breed), superclassFrom: container.superDecoder())
    }

    override func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: Keys.self)
        try container.encode(breed, forKey: .breed)
        try encodeAnimal(to: container.superEncoder())
    }
}

private final class GivenKeyDog: Dog {
    override init(name: String, breed: String) { super.init(name: name, breed: breed) }

    required init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: Keys.self)
        try super.init(
            breed: container.decode(String.self, forKey: .breed),
            superclassFrom: container.superDecoder(forKey: .animal)
        )
    }

    override func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: Keys.self)
        try encodeAnimal(to: container.superEncoder(forKey: .animal))
        try container.encode(breed, forKey: .breed)
    }
}

private final class ArrayDog: Dog {
    override init(name: String, breed: String) { super.init(name: name, breed: breed) }

    required init(from decoder: any Decoder) throws {
        var container = try decoder.unkeyedContainer()
        let animal = try container.superDecoder()
        try super.init(breed: container.decode(String.self), superclassFrom: animal)
    }

    override func encode(to encoder: any Encoder) throws {
        var container = encoder.unkeyedContainer()
        try encodeAnimal(to: container.superEncoder())
        try container.encode(breed)
    }
}

/// Both classes write their fields into one container, which each asks for.
private final class SameEncoderDog: Dog {
    override init(name: String, breed: String) { super.init(name: name, breed: breed) }

    required init(from decoder: any Decoder) throws { try super.init(from: decoder) }

    override func encode(to encoder: any Encoder) throws {
        try encodeAnimal(to: encoder)
        var container = encoder.container(keyedBy: Keys.self)
        try container.encode(breed, forKey: .breed)
    }
}

/// Writes over its superclass's `name`, once with a value and once with a null.
private final class Renamed: Animal {
    private enum Keys: String, CodingKey { case name, title }

    let title: String?

    override var fields: [String] { [name, title ?? ""] }

    init(name: String, title: String?) {
        self.title = title
        super.init(name: name)
    }

    required init(from decoder: any Decoder) throws {
        title = try decoder.container(keyedBy: Keys.self).decodeIfPresent(String.self, forKey: .title)
        try super.init(from: decoder)
    }

    override func encode(to encoder: any Encoder) throws {
        try super.encode(to: encoder)
        var container = encoder.container(keyedBy: Keys.self)
        try container.encode("draft", forKey: .title)
        try container.encodeNil(forKey: .title)
        try container.encode(name.uppercased(), forKey: .name)
        if let title { try container.encode(title, forKey: .title) }
    }
}

/// Asks for a container only when it has a note, as its subclass's encoder must allow.
private class Noted: Codable, Equatable {
    private enum Keys: String, CodingKey { case note }

    let note: String?

    init(note: String?) { self.note = note }

    required init(from decoder: any Decoder) throws {
        note = try decoder.container(keyedBy: Keys.self).decodeIfPresent(String.self, forKey: .note)
    }

    static func == (lhs: Noted, rhs: Noted) -> Bool { lhs.note == rhs.note }

    func encode(to encoder: any Encoder) throws {
        guard let note else { return }
        var container = encoder.container(keyedBy: Keys.self)
        try container.encode(note, forKey: .note)
    }
}

private final class NotedInKey: Noted {
    private enum Keys: CodingKey {}

    override init(note: String?) { super.init(note: note) }

    required init(from decoder: any Decoder) throws {
        try super.init(from: decoder.container(keyedBy: Keys.self).superDecoder())
    }

    override func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: Keys.self)
        try super.encode(to: container.superEncoder())
    }
}

private final class NotedInArray: Noted {
    override init(note: String?) { super.init(note: note) }

    required init(from decoder: any Decoder) throws {
        var container = try decoder.unkeyedContainer()
        try super.init(from: container.superDecoder())
    }

    override func encode(to encoder: any Encoder) throws {
        var container = encoder.unkeyedContainer()
        try super.encode(to: container.superEncoder())
    }
}

/// Has nothing to encode, so its subclass leaves it out, yet decodes it.
private class Marker: Codable {
    init() {
        // Nothing to store.
    }

    required init(from _: any Decoder) throws {
        // Nothing to read.
    }
}

private final class MarkedCount: Marker, Equatable {
    private enum Keys: String, CodingKey { case count }

    let count: Int

    init(count: Int) {
        self.count = count
        super.init()
    }

    required init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: Keys.self)
        count = try container.decode(Int.self, forKey: .count)
        try super.init(from: container.superDecoder())
    }

    static func == (lhs: MarkedCount, rhs: MarkedCount) -> Bool { lhs.count == rhs.count }

    override func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: Keys.self)
        try container.encode(count, forKey: .count)
    }
}

/// A superclass, encoded in each of the ways Swift offers (issue #183).
@Suite("What a superclass writes is kept")
struct SuperclassEncodingTests {
    @Test("a superclass encoded under a key of its own", arguments: SuperPlacement.allCases)
    func superclass(placement: SuperPlacement) throws {
        let base = MinimalCodableValue.dictionary(["name": .string("Rex")])
        let expected: MinimalCodableValue = switch placement {
        case .defaultKey: .dictionary(["super": base, "breed": .string("lab")])
        case .givenKey: .dictionary(["animal": base, "breed": .string("lab")])
        case .array: .array([base, .string("lab")])
        case .sameEncoder: .dictionary(["name": .string("Rex"), "breed": .string("lab")])
        }
        switch placement {
        case .defaultKey: try expectRoundTrip(DefaultKeyDog(name: "Rex", breed: "lab"), as: expected)
        case .givenKey: try expectRoundTrip(GivenKeyDog(name: "Rex", breed: "lab"), as: expected)
        case .array: try expectRoundTrip(ArrayDog(name: "Rex", breed: "lab"), as: expected)
        case .sameEncoder: try expectRoundTrip(SameEncoderDog(name: "Rex", breed: "lab"), as: expected)
        }
    }

    @Test("a key that a superclass has already written keeps the later value", arguments: ["Sir", nil])
    func keyWrittenTwice(title: String?) throws {
        try expectRoundTrip(
            Renamed(name: "REX", title: title),
            as: .dictionary(["name": .string("REX"), "title": title.map { .string($0) } ?? .null])
        )
    }

    @Test("a superclass that writes nothing is an empty dictionary")
    func emptySuperclass() throws {
        try expectRoundTrip(NotedInKey(note: nil), as: .dictionary(["super": .dictionary([:])]))
        try expectRoundTrip(NotedInArray(note: nil), as: .array([.dictionary([:])]))
    }

    @Test("a superclass that was left out can still be decoded")
    func missingSuperclass() throws {
        try expectRoundTrip(MarkedCount(count: 3), as: .dictionary(["count": .int(3)]))
        #expect(throws: (any Error).self, "one that has something to read is an error") {
            try MinimalDecoder.decode(NotedInKey.self, from: .dictionary([:]))
        }
    }

    @Test("asking for a superclass encoder twice doesn't stop the test run")
    func superEncoderTwice() throws {
        struct Twice: Encodable {
            func encode(to encoder: any Encoder) throws {
                var container = encoder.container(keyedBy: SuperKeys.self)
                try container.encodeNil(forKey: .super)
                try Animal(name: "Max").encode(to: container.superEncoder())
                try Animal(name: "Rex").encode(to: container.superEncoder())
            }
        }
        #expect(try MinimalEncoder.encode(Twice()) == .dictionary(["super": .dictionary(["name": .string("Rex")])]))
    }
}
