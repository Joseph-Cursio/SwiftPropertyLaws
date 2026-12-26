import PropertyLawMinimalTypes
import Testing

private struct Expiry: Codable, Equatable {
    let month: Int
    let year: Int
}

private enum InfoKey: String, CodingKey {
    case info
}

private enum Payment: Codable, Equatable {
    case cash
    case card(number: String, expiry: Expiry)
}

/// Writes to its containers in turn, and to `info` again after `rows` is done.
private struct Matrix: Codable, Equatable {
    private enum Keys: String, CodingKey { case info, rows }
    private enum InfoKeys: String, CodingKey { case label, total }
    private enum RowKeys: String, CodingKey { case cells }

    let label: String
    let rows: [[Int]]
    let total: Int

    init(label: String, rows: [[Int]], total: Int) {
        self.label = label
        self.rows = rows
        self.total = total
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: Keys.self)
        let info = try container.nestedContainer(keyedBy: InfoKeys.self, forKey: .info)
        label = try info.decode(String.self, forKey: .label)
        total = try info.decode(Int.self, forKey: .total)
        var list = try container.nestedUnkeyedContainer(forKey: .rows)
        rows = try (0 ..< (list.count ?? 1) - 1).map { _ in
            var cells = try list.nestedContainer(keyedBy: RowKeys.self).nestedUnkeyedContainer(forKey: .cells)
            return try (0 ..< (cells.count ?? 0)).map { _ in try cells.decode(Int.self) }
        }
        var last = try list.nestedUnkeyedContainer()
        guard try last.decode(Int.self) == total else {
            throw DecodingError.dataCorruptedError(in: last, debugDescription: "the totals differ")
        }
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: Keys.self)
        var info = container.nestedContainer(keyedBy: InfoKeys.self, forKey: .info)
        var list = container.nestedUnkeyedContainer(forKey: .rows)
        try info.encode(label, forKey: .label)
        for row in rows {
            var fields = list.nestedContainer(keyedBy: RowKeys.self)
            var cells = fields.nestedUnkeyedContainer(forKey: .cells)
            for cell in row { try cells.encode(cell) }
        }
        var last = list.nestedUnkeyedContainer()
        try last.encode(total)
        try info.encode(total, forKey: .total)
    }
}

private struct SplitAddress: Codable, Equatable {
    private enum Keys: String, CodingKey { case address, tags }
    private enum AddressKeys: String, CodingKey { case street, city }

    let street: String
    let city: String
    let tags: [String]

    init(street: String, city: String, tags: [String]) {
        self.street = street
        self.city = city
        self.tags = tags
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: Keys.self)
        let address = try container.nestedContainer(keyedBy: AddressKeys.self, forKey: .address)
        street = try address.decode(String.self, forKey: .street)
        city = try address.decode(String.self, forKey: .city)
        tags = try container.decode([String].self, forKey: .tags)
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: Keys.self)
        var first = container.nestedContainer(keyedBy: AddressKeys.self, forKey: .address)
        try first.encode(street, forKey: .street)
        var second = container.nestedContainer(keyedBy: AddressKeys.self, forKey: .address)
        try second.encode(city, forKey: .city)
        for tag in tags {
            var list = container.nestedUnkeyedContainer(forKey: .tags)
            try list.encode(tag)
        }
    }
}

/// Writes what another value writes, and adds a field to it.
private struct Tagged: Codable, Equatable {
    private enum Keys: String, CodingKey { case tag, expiry }
    private enum ExpiryKeys: String, CodingKey { case day }

    let expiry: Expiry
    let tag: String
    let day: Int

    init(expiry: Expiry, tag: String, day: Int) {
        self.expiry = expiry
        self.tag = tag
        self.day = day
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: Keys.self)
        expiry = try decoder.singleValueContainer().decode(Expiry.self)
        tag = try container.decode(String.self, forKey: .tag)
        day = try container.nestedContainer(keyedBy: ExpiryKeys.self, forKey: .expiry).decode(Int.self, forKey: .day)
        guard try container.decode(Expiry.self, forKey: .expiry) == expiry else {
            throw DecodingError.dataCorruptedError(forKey: .expiry, in: container, debugDescription: "they differ")
        }
    }

    func encode(to encoder: any Encoder) throws {
        var single = encoder.singleValueContainer()
        try single.encode(expiry)
        var container = encoder.container(keyedBy: Keys.self)
        try container.encode(tag, forKey: .tag)
        try container.encode(expiry, forKey: .expiry)
        var nested = container.nestedContainer(keyedBy: ExpiryKeys.self, forKey: .expiry)
        try nested.encode(day, forKey: .day)
    }
}

/// Asks its encoder for an array once for each number.
private struct Pair: Codable, Equatable {
    let first: Int
    let second: Int

    init(first: Int, second: Int) {
        self.first = first
        self.second = second
    }

    init(from decoder: any Decoder) throws {
        var container = try decoder.unkeyedContainer()
        first = try container.decode(Int.self)
        second = try container.decode(Int.self)
    }

    func encode(to encoder: any Encoder) throws {
        for number in [first, second] {
            var container = encoder.unkeyedContainer()
            try container.encode(number)
        }
    }
}

/// Asks for a container only when it has a note.
private struct Note: Codable, Equatable {
    private enum Keys: String, CodingKey { case text }

    let text: String?

    init(text: String?) { self.text = text }

    init(from decoder: any Decoder) throws {
        text = try decoder.container(keyedBy: Keys.self).decodeIfPresent(String.self, forKey: .text)
    }

    func encode(to encoder: any Encoder) throws {
        guard let text else { return }
        var container = encoder.container(keyedBy: Keys.self)
        try container.encode(text, forKey: .text)
    }
}

/// Nested containers (issue #183). What was written into them was dropped, so a
/// correct type failed its round trip.
@Suite("What is written into a nested container is kept")
struct NestedContainerTests {
    @Test("the values of an enum case")
    func enumCaseValues() throws {
        let card = MinimalCodableValue.dictionary([
            "number": .string("4242"),
            "expiry": .dictionary(["month": .int(2), "year": .int(30)]),
        ])
        try expectRoundTrip(
            [Payment.cash, .card(number: "4242", expiry: .init(month: 2, year: 30))],
            as: .array([
                .dictionary(["cash": .dictionary([:])]),
                .dictionary(["card": card]),
            ])
        )
    }

    @Test("a container in a container, of each kind in each kind")
    func everyNesting() throws {
        try expectRoundTrip(
            Matrix(label: "m", rows: [[1, 2], [], [3]], total: 6),
            as: .dictionary([
                "info": .dictionary(["label": .string("m"), "total": .int(6)]),
                "rows": .array([
                    .dictionary(["cells": .array([.int(1), .int(2)])]),
                    .dictionary(["cells": .array([])]),
                    .dictionary(["cells": .array([.int(3)])]),
                    .array([.int(6)]),
                ]),
            ])
        )
    }

    @Test("the same nested container, asked for twice")
    func nestedTwice() throws {
        try expectRoundTrip(
            SplitAddress(street: "Elm", city: "Oslo", tags: ["a", "b"]),
            as: .dictionary([
                "address": .dictionary(["street": .string("Elm"), "city": .string("Oslo")]),
                "tags": .array([.string("a"), .string("b")]),
            ])
        )
        try expectRoundTrip(Pair(first: 1, second: 2), as: .array([.int(1), .int(2)]))
    }

    @Test("a container over a value that was encoded before")
    func addingToAnEncodedValue() throws {
        let fields: [String: MinimalCodableValue] = ["month": .int(2), "year": .int(30)]
        let nested = MinimalCodableValue.dictionary(fields.merging(["day": .int(9)]) { $1 })
        try expectRoundTrip(
            Tagged(expiry: Expiry(month: 2, year: 30), tag: "t", day: 9),
            as: .dictionary(fields.merging(["tag": .string("t"), "expiry": nested]) { $1 })
        )
    }

    @Test("a value that writes nothing is an empty dictionary, and a nil one is null")
    func writingNothing() throws {
        let tree = MinimalCodableValue.array([.dictionary([:]), .dictionary(["text": .string("x")]), .null])
        try expectRoundTrip([Note(text: nil), Note(text: "x"), nil], as: tree)
        try expectRoundTrip(["note": Note(text: nil)], as: .dictionary(["note": .dictionary([:])]))
    }
    #if compiler(>=6.2) && os(macOS)
    /// `JSONEncoder` stops here too. Going on would drop what the first container was given.
    @Test("one key for two kinds of container stops the test run")
    func twoKindsUnderOneKey() async throws {
        let result = try await #require(processExitsWith: .failure, observing: [\.standardErrorContent]) {
            struct TwoKinds: Encodable {
                func encode(to encoder: any Encoder) throws {
                    var container = encoder.container(keyedBy: InfoKey.self)
                    _ = container.nestedContainer(keyedBy: InfoKey.self, forKey: .info)
                    _ = container.nestedUnkeyedContainer(forKey: .info)
                }
            }
            _ = try MinimalEncoder.encode(TwoKinds())
        }
        #if DEBUG
        let message = String(bytes: result.standardErrorContent, encoding: .utf8) ?? ""
        #expect(message.contains("key 'info' already holds something else"), "\(message)")
        #else
        _ = result // A release build stops too, but doesn't print why.
        #endif
    }
    #endif
}
