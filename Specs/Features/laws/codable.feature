Feature: What the round-trip laws catch
  A value that is encoded and decoded, or turned into text and back, should come back the same. These examples show
  what the `Codable` check reports, how to allow a loss that is meant, and what each codec adds. Each type is
  checked on its `samples`.

  Rule: The decoded value must equal the original, unless you choose another mode

    Scenario Outline: A type that loses nothing, with the codec <codec>
      Given the type:
        """swift
        struct LoyalCustomer: Codable, Equatable, Sampled {
            static let samples = [Self(name: "Ana", points: 40), Self(name: "Zoë \"Z\"", points: -1)]

            let name: String
            let points: Int
        }
        """
      And the codec "<codec>"
      When the Codable round trip is checked
      Then no law is broken

      Examples:
        | codec        |
        | .json        |
        | .binaryPlist |
        | .minimal     |

    Scenario: A field that is not decoded is a warning that shows both values
      Given the type:
        """swift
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
        """
      When the Codable round trip is checked
      Then the broken laws are:
        | law                             | tier         | the check |
        | Codable.roundTripFidelity[JSON] | Conventional | warns     |
      And the counterexample to "Codable.roundTripFidelity[JSON]" mentions "restored = ShopAccount(name: \"Ana\", password: \"hidden\")"

    Scenario: Your own codec is checked, and named in the result
      ISO 8601 dates are written in whole seconds, so half a second is lost.

      Given the type:
        """swift
        struct TastingAppointment: Codable, Equatable, Sampled {
            static let samples = [Self(guest: "Ana", start: Date(timeIntervalSince1970: 0.5))]

            let guest: String
            let start: Date
        }
        """
      And the codec "JSON with ISO 8601 dates"
      When the Codable round trip is checked
      Then the broken laws are "Codable.roundTripFidelity[JSON(iso8601)]"

  Rule: .partial compares only the fields you list

    Scenario: A lost field that is not listed is only noted
      Given the type:
        """swift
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
        """
      And the round-trip mode ".partial(fields: [\.name])"
      When the Codable round trip is checked
      Then no law is broken
      And the near-misses are:
        | law                             | near-miss                            |
        | Codable.roundTripFidelity[JSON] | field password: "tea4two" → "hidden" |

    Scenario: A lost field that is listed is reported
      Given the type:
        """swift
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
        """
      And the round-trip mode ".partial(fields: [\.name, \.password])"
      When the Codable round trip is checked
      Then the broken laws are "Codable.roundTripFidelity[JSON]"
      And the counterexample to "Codable.roundTripFidelity[JSON]" mentions "password differs: \"tea4two\" vs \"hidden\""

    Scenario: A listed date that lost half a second is reported
      A date prints whole seconds only, so both print the same text.

      Given the type:
        """swift
        struct TastingAppointment: Codable, Equatable, Sampled {
            static let samples = [Self(guest: "Ana", start: Date(timeIntervalSince1970: 0.5))]

            let guest: String
            let start: Date
        }
        """
      And the codec "JSON with ISO 8601 dates"
      And the round-trip mode ".partial(fields: [\.start])"
      When the Codable round trip is checked
      Then the broken laws are "Codable.roundTripFidelity[JSON(iso8601)]"
      And the counterexample to "Codable.roundTripFidelity[JSON(iso8601)]" mentions "they print the same, but are not equal"

    # Nothing is compared, so a type that loses everything passes. Should an empty list be refused?
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/182
    @undecided
    Scenario: With no field listed, every loss passes
      Given the type:
        """swift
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
        """
      And the round-trip mode ".partial(fields: [])"
      When the Codable round trip is checked
      Then no law is broken

  Rule: .semantic uses your own comparison, and lists what changed

    Scenario: Spaces that are trimmed on purpose are only noted
      Given the type:
        """swift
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
        """
      And the round-trip mode ".semantic(equivalent: isSame)"
      When the Codable round trip is checked
      Then no law is broken
      And the near-misses are:
        | law                             | near-miss                                 |
        | Codable.roundTripFidelity[JSON] | field text: " Lovely tea " → "Lovely tea" |

  Rule: A value that can't be encoded is reported in every mode

    Scenario Outline: JSON has no infinity, with the mode <mode>
      Given the type:
        """swift
        struct SpeedLimit: Codable, Equatable, Sampled {
            static let samples = [Self(road: "A1", speed: .infinity)]

            let road: String
            let speed: Double

            static func isSame(_: Self, _: Self) -> Bool {
                true
            }
        }
        """
      And the round-trip mode "<mode>"
      When the Codable round trip is checked
      Then the broken laws are "Codable.roundTripFidelity[JSON]"
      And the counterexample to "Codable.roundTripFidelity[JSON]" mentions "encode/decode threw:"

      Examples:
        | mode                          |
        | .strict                       |
        | .semantic(equivalent: isSame) |
        | .partial(fields: [])          |

  Rule: The .minimal codec keeps number types apart, which JSON does not

    Scenario Outline: A count encoded as Int and decoded as UInt8, with the codec <codec>
      Given the type:
        """swift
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
        """
      And the codec "<codec>"
      When the Codable round trip is checked
      Then <outcome>

      Examples:
        | codec    | outcome                                                         |
        | .json    | no law is broken                                                |
        | .minimal | the broken laws are "Codable.roundTripFidelity[MinimalEncoder]" |

  Rule: The .minimal codec gives back what it was given

    Scenario: An enum whose case holds a value comes back the same
      Given the type:
        """swift
        enum TeaPayment: Codable, Equatable, Sampled {
            case cash
            case card(number: String)

            static let samples = [Self.cash, .card(number: "4242")]
        }
        """
      And the codec ".minimal"
      When the Codable round trip is checked
      Then no law is broken

    Scenario: Infinity comes back the same
      Given the type:
        """swift
        struct SpeedLimit: Codable, Equatable, Sampled {
            static let samples = [Self(road: "A1", speed: .infinity)]

            let road: String
            let speed: Double

            static func isSame(_: Self, _: Self) -> Bool {
                true
            }
        }
        """
      And the codec ".minimal"
      When the Codable round trip is checked
      Then no law is broken

    Scenario: A value 100 levels deep comes back the same
      Given the type:
        """swift
        struct GiftBox: Codable, Equatable, Sampled {
            static let samples = [(1 ... 100).reduce(Self(inside: [])) { box, _ in Self(inside: [box]) }]

            let inside: [Self]
        }
        """
      And the codec ".minimal"
      When the Codable round trip is checked
      Then no law is broken

  Rule: Raw values and descriptions must turn back into the value they came from

    Scenario: A raw value its own type can't read
      Given the type:
        """swift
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
        """
      When the RawRepresentable laws are checked
      Then the check throws, naming these laws:
        | law                        | tier   |
        | RawRepresentable.roundTrip | Strict |

    Scenario: A description its own type can't read
      Given the type:
        """swift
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
        """
      When the LosslessStringConvertible laws are checked
      Then the check throws, naming these laws:
        | law                                 | tier   |
        | LosslessStringConvertible.roundTrip | Strict |
