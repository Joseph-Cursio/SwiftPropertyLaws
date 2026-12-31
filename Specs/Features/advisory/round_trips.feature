Feature: Which functions `--advisory` says may undo each other
  Decoding what was encoded should give the same value back. `swift package propertylawcheck discover --advisory` looks
  for two functions that may have such a round trip, and prints the property to test. It compares names and types as
  they are written, and runs nothing (docs/Protocols/SwiftPropertyLaws PRD.md, §5.5).

  Rule: Types that invert and names that belong together are a pair

    Scenario: The note says which property to write, and why
      Given the source file:
        """swift
        enum OrderCoder {
          static func encode(_ order: Order) -> Data { order.data }
          static func decode(_ data: Data) -> Order { Order(data: data) }
        }
        """
      When discovery runs with "--advisory"
      Then discovery prints this advice:
        """
        PropertyLawDiscoveryTool: 1 round-trip pair candidate(s):
          note: OrderCoder.encode(_:) and OrderCoder.decode(_:) form a round-trip pair candidate.
                Consider writing a property that asserts decode(encode(x)) == x for all x.
                confidence: high
                evidence: signature inverse (Order → Data, Data → Order) + name pair (encode/decode)
        """

    Scenario Outline: It knows <first> and <second>, in whichever order they are declared
      Given the source file:
        """swift
        enum OrderCoder {
          static func <second>(_ data: Data) -> Order { Order(data: data) }
          static func <first>(_ order: Order) -> Data { order.data }
        }
        """
      When discovery runs with "--advisory"
      Then discovery suggests these round trips:
        | in         | property                  | confidence |
        | OrderCoder | <second>(<first>(x)) == x | high       |

      Examples:
        | first     | second      |
        | encode    | decode      |
        | serialize | deserialize |
        | encrypt   | decrypt     |
        | compress  | decompress  |
        | marshal   | unmarshal   |
        | pack      | unpack      |
        | format    | parse       |
        | push      | pop         |

    # The value 7 survives a round trip even when the spelling "007" becomes "7".
    Scenario: What is formatted should parse back
      Given the source file:
        """swift
        enum CentsText {
          static func format(_ cents: Int) -> String { String(cents) }
          static func parse(_ text: String) throws -> Int { try Int(text, format: .number) }
        }
        """
      When discovery runs with "--advisory"
      Then discovery prints this advice:
        """
        PropertyLawDiscoveryTool: 1 round-trip pair candidate(s):
          note: CentsText.format(_:) and CentsText.parse(_:) form a round-trip pair candidate.
                Consider writing a property that asserts parse(format(x)) == x for all x.
                confidence: high
                evidence: signature inverse (Int → String, String → Int) + name pair (format/parse)
        """

    Scenario: A decoder that throws is still a pair
      Given the source file:
        """swift
        enum OrderCoder {
          static func encode(_ order: Order) throws -> Data { try order.data }
          static func decode(_ data: Data) throws -> Order { try Order(data: data) }
        }
        """
      When discovery runs with "--advisory"
      Then discovery suggests these round trips:
        | in         | property               | confidence |
        | OrderCoder | decode(encode(x)) == x | high       |

    # An optional result is a common way to say that decoding can fail, and the round trip is as real as with `throws`.
    # The types are compared as written, and `Order?` is not `Order`. Should it be a pair?
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/158
    @undecided
    Scenario: A decoder that returns an optional is shown only at the lowest level
      Given the source file:
        """swift
        enum OrderCoder {
          static func encode(_ order: Order) -> Data { order.data }
          static func decode(_ data: Data) -> Order? { Order(data: data) }
        }
        """
      When discovery runs with "--advisory --advisory-min medium"
      Then discovery suggests no round trip
      When discovery runs with "--advisory --advisory-min low"
      Then discovery suggests these round trips:
        | in         | property               | confidence |
        | OrderCoder | decode(encode(x)) == x | low        |

  Rule: `@Discoverable(group:)` stands in for the names

    Scenario: Two functions of one group are a pair, whatever their names
      The functions of `Backup` are in two different groups, so they get no note.

      Given the source file:
        """swift
        enum Archive {
          @Discoverable(group: "archive") static func freeze(_ order: Order) -> Data { order.data }
          @Discoverable(group: "archive") static func thaw(_ data: Data) -> Order { Order(data: data) }
        }

        enum Backup {
          @Discoverable(group: "nightly") static func freeze(_ order: Order) -> Data { order.data }
          @Discoverable(group: "weekly") static func thaw(_ data: Data) -> Order { Order(data: data) }
        }
        """
      When discovery runs with "--advisory"
      Then discovery suggests these round trips:
        | in      | property             | confidence |
        | Archive | thaw(freeze(x)) == x | high       |

    Scenario: It works outside a type too
      Given the source file:
        """swift
        @Discoverable(group: "archive") func freeze(_ order: Order) -> Data { order.data }
        @Discoverable(group: "archive") func thaw(_ data: Data) -> Order { Order(data: data) }
        """
      When discovery runs with "--advisory"
      Then discovery suggests these round trips:
        | in       | property             | confidence |
        | <module> | thaw(freeze(x)) == x | high       |

    # These are the names in the documentation of `@Discoverable`. The names don't say which function goes first, so the
    # alphabet decides, and here `x` is any Data, which a correct pair may reject. Should the note say it another way?
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/159
    @undecided
    Scenario: The function that comes first in the alphabet is applied first
      Given the source file:
        """swift
        enum Wire {
          @Discoverable(group: "wire") static func toBytes(_ order: Order) -> Data { order.data }
          @Discoverable(group: "wire") static func fromBytes(_ data: Data) -> Order { Order(data: data) }
        }
        """
      When discovery runs with "--advisory"
      Then discovery suggests these round trips:
        | in   | property                   | confidence |
        | Wire | toBytes(fromBytes(x)) == x | high       |

  Rule: `--advisory-min` shows weaker candidates

    Scenario: Types without names are medium, and names without types are low
      Given the source file:
        """swift
        enum Archive {
          static func freeze(_ order: Order) -> Data { order.data }
          static func thaw(_ data: Data) -> Order { Order(data: data) }
        }

        struct Basket {
          var items: [String]
          mutating func push(_ item: String) { items.append(item) }
          mutating func pop() -> String? { items.popLast() }
        }
        """
      When discovery runs with "--advisory"
      Then discovery suggests no round trip
      When discovery runs with "--advisory --advisory-min medium"
      Then discovery suggests these round trips:
        | in      | property             | confidence |
        | Archive | thaw(freeze(x)) == x | medium     |
      When discovery runs with "--advisory --advisory-min low"
      Then discovery suggests these round trips:
        | in      | property             | confidence |
        | Archive | thaw(freeze(x)) == x | medium     |
        | Basket  | pop(push(x)) == x    | low        |

  Rule: Both functions belong to one type, or to none

    Scenario: A type and its extensions count as one, and free functions pair with each other
      `Reader` can decode what `Writer` encodes, but they are two types.

      Given the source file:
        """swift
        struct OrderCoder {
          static func encode(_ order: Order) -> Data { order.data }
        }

        extension OrderCoder {
          static func decode(_ data: Data) -> Order { Order(data: data) }
        }

        func serialize(_ order: Order) -> Data { order.data }
        func deserialize(_ data: Data) -> Order { Order(data: data) }

        struct Writer { static func encode(_ order: Order) -> Data { order.data } }
        struct Reader { static func decode(_ data: Data) -> Order { Order(data: data) } }
        """
      When discovery runs with "--advisory"
      Then discovery suggests these round trips:
        | in         | property                       | confidence |
        | OrderCoder | decode(encode(x)) == x         | high       |
        | <module>   | deserialize(serialize(x)) == x | high       |

    Scenario: Generic functions are left out
      Given the source file:
        """swift
        enum AnyCoder {
          static func encode<V: Encodable>(_ value: V) throws -> Data { try JSONEncoder().encode(value) }
          static func decode<V: Decodable>(_ data: Data) throws -> V { try JSONDecoder().decode(V.self, from: data) }
        }

        enum OrderCoder {
          static func encode(_ order: Order) -> Data { order.data }
          static func decode(_ data: Data) -> Order { Order(data: data) }
        }
        """
      When discovery runs with "--advisory --advisory-min low"
      Then discovery suggests these round trips:
        | in         | property               | confidence |
        | OrderCoder | decode(encode(x)) == x | high       |

    # The command reads the sources of the modules the target depends on, "for declarations only" (PRD, §5.3). The advice
    # should be about the target, and the target can't even call these functions.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/152
    @wip
    Scenario: Functions of a module the target depends on are left out
      Given the source file:
        """swift
        struct Price: Equatable {
          let cents: Int
        }
        """
      And the target depends on the module Banking, which has the source file:
        """swift
        enum TokenCoder {
          static func encode(_ token: Token) -> Data { token.data }
          static func decode(_ data: Data) -> Token { Token(data: data) }
        }
        """
      When discovery runs with "--advisory"
      Then discovery suggests no round trip
