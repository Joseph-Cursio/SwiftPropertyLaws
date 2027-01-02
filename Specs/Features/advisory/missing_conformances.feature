Feature: Which types `--advisory` says could declare a protocol
  A type can have the members a protocol asks for and never say that it conforms. No law is checked for it then.
  `swift package propertylawcheck discover --advisory` prints a note about each such type. The notes are advice: they
  fail nothing (docs/Protocols/SwiftPropertyLaws PRD.md, §5.4), and the generated file stays the same.

  Rule: A member written for a protocol leads to a note

    Scenario: The note says what the type has, and which check to run once it conforms
      Given the source file:
        """swift
        struct Price {
          let cents: Int
          static func == (first: Price, second: Price) -> Bool { first.cents == second.cents }
        }
        """
      When discovery runs with "--advisory"
      Then discovery prints this advice:
        """
        PropertyLawDiscoveryTool: 1 advisory suggestion(s):
          note: Price defines `static func ==` but does not declare Equatable.
                Consider conforming and running checkEquatablePropertyLaws to verify the laws hold.
                confidence: high
        """

    Scenario: It knows the members of four protocols
      Given the source file:
        """swift
        struct Price {
          let cents: Int
          static func == (first: Price, second: Price) -> Bool { first.cents == second.cents }
        }

        struct Barcode {
          let digits: String
          func hash(into hasher: inout Hasher) { hasher.combine(digits) }
        }

        struct Weight {
          let grams: Int
          static func < (first: Weight, second: Weight) -> Bool { first.grams < second.grams }
        }

        struct Coupon {
          let code: String
          init(from decoder: any Decoder) throws { code = try decoder.singleValueContainer().decode(String.self) }
          func encode(to encoder: any Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(code)
          }
        }
        """
      When discovery runs with "--advisory"
      Then discovery suggests these conformances:
        | type    | defines                              | protocol   |
        | Barcode | `func hash(into:)`                   | Hashable   |
        | Coupon  | `func encode(to:)` and `init(from:)` | Codable    |
        | Price   | `static func ==`                     | Equatable  |
        | Weight  | `static func <`                      | Comparable |

    Scenario: Codable needs both halves, which can be in different places
      `Receipt` can only be written, so only `Coupon` gets a note.

      Given the source file:
        """swift
        struct Receipt {
          let total: Int
          func encode(to encoder: any Encoder) throws { try total.encode(to: encoder) }
        }

        struct Coupon {
          let code: String
          func encode(to encoder: any Encoder) throws { try code.encode(to: encoder) }
        }

        extension Coupon {
          init(from decoder: any Decoder) throws { self.init(code: try String(from: decoder)) }
        }
        """
      When discovery runs with "--advisory"
      Then discovery suggests these conformances:
        | type   | defines                              | protocol |
        | Coupon | `func encode(to:)` and `init(from:)` | Codable  |

    Scenario: Equatable is left out when Hashable or Comparable is suggested, since each includes it
      Given the source file:
        """swift
        struct Barcode {
          let digits: String
          static func == (first: Barcode, second: Barcode) -> Bool { first.digits == second.digits }
          func hash(into hasher: inout Hasher) { hasher.combine(digits) }
        }

        struct Weight {
          let grams: Int
          static func == (first: Weight, second: Weight) -> Bool { first.grams == second.grams }
          static func < (first: Weight, second: Weight) -> Bool { first.grams < second.grams }
        }
        """
      When discovery runs with "--advisory"
      Then discovery suggests these conformances:
        | type    | defines            | protocol   |
        | Barcode | `func hash(into:)` | Hashable   |
        | Weight  | `static func <`    | Comparable |

  Rule: A type that has the protocol already gets no note

    Scenario: The declaration can be on the type or on an extension, or name a protocol that includes it
      `Strideable` includes Comparable, and Encodable with Decodable is Codable. Only `Barcode` declares nothing.

      Given the source file:
        """swift
        struct Price: Equatable {
          let cents: Int
          static func == (first: Price, second: Price) -> Bool { first.cents == second.cents }
        }

        struct Weight {
          let grams: Int
          static func < (first: Weight, second: Weight) -> Bool { first.grams < second.grams }
        }

        extension Weight: Comparable {}

        struct Shelf: Strideable {
          let number: Int
          static func < (first: Shelf, second: Shelf) -> Bool { first.number < second.number }
          func distance(to other: Shelf) -> Int { other.number - number }
          func advanced(by steps: Int) -> Shelf { Shelf(number: number + steps) }
        }

        struct Coupon: Encodable, Decodable {
          let code: String
          init(from decoder: any Decoder) throws { code = try String(from: decoder) }
          func encode(to encoder: any Encoder) throws { try code.encode(to: encoder) }
        }

        struct Barcode {
          let digits: String
          func hash(into hasher: inout Hasher) { hasher.combine(digits) }
        }
        """
      When discovery runs with "--advisory"
      Then discovery suggests these conformances:
        | type    | defines            | protocol |
        | Barcode | `func hash(into:)` | Hashable |

    Scenario: A type that discovery skips gets no note for what it declares
      Given the source file:
        """swift
        public struct Price: Equatable {
          let cents: Int
          public static func == (first: Price, second: Price) -> Bool { first.cents == second.cents }
        }
        """
      When discovery runs with "--advisory"
      Then discovery suggests no conformance

    # The PRD (§5.4) gives a note only when the protocol is not already declared. These types have it, and the note says
    # they don't.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/151
    @wip
    Scenario Outline: <type> gets no note
      Given the source file:
        """swift
        <code>
        """
      When discovery runs with "--advisory"
      Then discovery suggests no conformance

      Examples:
        | type                                             | code |
        | An option set (always Equatable)                 | struct Toppings: OptionSet { let rawValue: Int; static func == (first: Toppings, second: Toppings) -> Bool { first.rawValue == second.rawValue } } |
        | A type whose own protocol includes Hashable      | protocol Identifier: Hashable {}; struct OrderID: Identifier { let number: Int; func hash(into hasher: inout Hasher) { hasher.combine(number) } } |
        | A type that conforms to `Swift.Hashable`         | struct Barcode: Swift.Hashable { let digits: String; func hash(into hasher: inout Hasher) { hasher.combine(digits) } } |

    # A subclass has the protocols of its superclass. Declaring Hashable again, as the note says to, doesn't compile.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/151
    @wip
    Scenario: A subclass gets no note for what its superclass declares
      Given the source file:
        """swift
        class Account: Hashable {
          let number = 0
          static func == (first: Account, second: Account) -> Bool { first.number == second.number }
          func hash(into hasher: inout Hasher) { hasher.combine(number) }
        }

        final class SavingsAccount: Account {
          let rate = 2
          override func hash(into hasher: inout Hasher) {
            super.hash(into: &hasher)
            hasher.combine(rate)
          }
        }
        """
      When discovery runs with "--advisory"
      Then discovery suggests no conformance

  Rule: Nothing else leads to a note

    # A protocol can't conform to Equatable, and no check can run on a protocol, so nobody can do what the note says.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/151
    @wip
    Scenario: An extension of a protocol gets no note
      Given the source file:
        """swift
        protocol Discount {
          var percent: Int { get }
        }

        extension Discount {
          static func == (first: Self, second: Self) -> Bool { first.percent == second.percent }
        }
        """
      When discovery runs with "--advisory"
      Then discovery suggests no conformance

    # Only the member's name and first label are read. The types beside them say it is not the protocol's member, so
    # this is false advice, which the PRD (§8) wants to be rare.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/153
    @wip
    Scenario Outline: <member> is not a reason to suggest <protocol>
      Given the source file:
        """swift
        <code>
        """
      When discovery runs with "--advisory"
      Then discovery suggests no conformance

      Examples:
        | member                               | protocol   | code |
        | An `==` with a value of another type | Equatable  | struct Price { let cents: Int; static func == (price: Price, cents: Int) -> Bool { price.cents == cents } } |
        | A `<` that builds a query            | Comparable | struct Column { let name: String; static func < (column: Column, limit: Int) -> String { "\(column.name) < \(limit)" } } |
        | Reading and writing a file           | Codable    | struct Album { init(from file: URL) {}; func encode(to file: URL) {} } |

    # The command reads the sources of the modules the target depends on, "for declarations only" (PRD, §5.3). The notes
    # should be about the target. `Currency` belongs to another module, and it does declare Equatable.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/152
    @wip
    Scenario: A type of a module the target depends on gets no note
      Given the source file:
        """swift
        struct Price: Equatable {
          let cents: Int
        }
        """
      And the target depends on the module Banking, which has the source file:
        """swift
        public struct Currency: Equatable, Sendable {
          public let code: String
          public static func == (first: Currency, second: Currency) -> Bool { first.code == second.code }
        }
        """
      When discovery runs with "--advisory"
      Then discovery suggests no conformance
