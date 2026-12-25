import Foundation
import PropertyLawKit

struct LoyalCustomer: Codable, Equatable, Sampled {
    static let samples = [Self(name: "Ana", points: 40), Self(name: "Zoë \"Z\"", points: -1)]

    let name: String
    let points: Int
}

struct ShopAccount: Codable, Equatable, Sampled {
    static let samples = [Self(name: "Ana", password: "tea4two")]

    let name: String
    let password: String

    init(name: String, password: String) {
        self.name = name
        self.password = password
    }

    init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        name = try fields.decode(String.self, forKey: .name)
        password = "hidden"
    }
}

struct TastingAppointment: Codable, Equatable, Sampled {
    static let samples = [Self(guest: "Ana", start: Date(timeIntervalSince1970: 0.5))]

    let guest: String
    let start: Date
}

struct SpeedLimit: Codable, Equatable, Sampled {
    static let samples = [Self(road: "A1", speed: .infinity)]

    let road: String
    let speed: Double

    static func isSame(_: Self, _: Self) -> Bool {
        true
    }
}

struct ShelfStock: Codable, Equatable, Sampled {
    static let samples = [Self(count: 12)]

    let count: Int

    init(count: Int) {
        self.count = count
    }

    init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        count = Int(try fields.decode(UInt8.self, forKey: .count))
    }
}

enum TeaPayment: Codable, Equatable, Sampled {
    case cash
    case card(number: String)

    static let samples = [Self.cash, .card(number: "4242")]
}

struct GiftBox: Codable, Equatable, Sampled {
    static let samples = [(1 ... 100).reduce(Self(inside: [])) { box, _ in Self(inside: [box]) }]

    let inside: [Self]
}

struct PercentDiscount: RawRepresentable, Equatable, Sampled {
    static let samples = [Self(percent: 20)]

    let percent: Int

    var rawValue: String {
        "\(percent)%"
    }

    init(percent: Int) {
        self.percent = percent
    }

    init?(rawValue: String) {
        guard let number = Int(rawValue) else {
            return nil
        }
        percent = number
    }
}

struct OpeningTime: LosslessStringConvertible, Equatable, Sampled {
    static let samples = [Self(hour: 9, minute: 5)]

    let hour: Int
    let minute: Int

    var description: String {
        "\(hour):\(minute)"
    }

    init(hour: Int, minute: Int) {
        self.hour = hour
        self.minute = minute
    }

    init?(_ description: String) {
        let parts = description.split(separator: ":")
        guard parts.count == 2, parts[1].count == 2, let hours = Int(parts[0]), let minutes = Int(parts[1]) else {
            return nil
        }
        self.init(hour: hours, minute: minutes)
    }
}

struct TeaReview: Codable, Equatable, Sampled {
    static let samples = [Self(author: "Ana", text: " Lovely tea ")]

    let author: String
    let text: String

    init(author: String, text: String) {
        self.author = author
        self.text = text
    }

    init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        author = try fields.decode(String.self, forKey: .author)
        text = try fields.decode(String.self, forKey: .text).trimmingCharacters(in: .whitespaces)
    }

    static func isSame(_ left: Self, _ right: Self) -> Bool {
        left.author == right.author
            && left.text.trimmingCharacters(in: .whitespaces) == right.text.trimmingCharacters(in: .whitespaces)
    }
}

/// The types of the feature about round trips.
extension KitFixtures {
    static let roundTrips = [
        LibraryRoundTrip(LoyalCustomer.self),
        LibraryRoundTrip(ShopAccount.self, fields: ["name": \.name, "password": \.password]),
        LibraryRoundTrip(TastingAppointment.self, fields: ["guest": \.guest, "start": \.start]),
        LibraryRoundTrip(TeaReview.self, isSame: TeaReview.isSame),
        LibraryRoundTrip(SpeedLimit.self, isSame: SpeedLimit.isSame),
        LibraryRoundTrip(ShelfStock.self),
        LibraryRoundTrip(TeaPayment.self),
        LibraryRoundTrip(GiftBox.self),
    ]

    static let forRoundTrips = roundTrips.map { KitFixture($0.typeName, checks: [:]) } + [
        KitFixture("PercentDiscount", checks: [
            "RawRepresentable": .rawRepresentable(samplesOf: PercentDiscount.self),
        ]),
        KitFixture("OpeningTime", checks: [
            "LosslessStringConvertible": .losslessString(samplesOf: OpeningTime.self),
        ]),
    ]
}
