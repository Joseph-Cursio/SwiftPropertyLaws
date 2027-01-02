Feature: The protocols a type declares decide which law checks it gets
  There are two ways to have the tests written. `@PropertyLawSuite` writes them for the type it is attached to, and
  `swift package propertylawcheck discover` writes them for a whole target. Both read the protocols a type names, and
  both choose the checks by one rule (docs/Protocols/SwiftPropertyLaws PRD.md, §4.3 and §5.3). Discovery then leaves out
  those that can't compile because the type isn't Equatable.

  # A name such as `Hashable` stands for the check `checkHashablePropertyLaws`.

  Rule: Each protocol gets its check, unless another one's check already covers it

    Scenario Outline: A type that declares `<declares>` gets <checks>
      Given a type that declares "<declares>"
      Then the macro and discovery both write the checks "<checks>"

      Examples: Values
        | declares                | checks                  |
        | Equatable               | Equatable               |
        | Equatable, Hashable     | Hashable                |
        | Equatable, Comparable   | Comparable              |
        | Hashable, Comparable    | Hashable, Comparable    |
        | Hashable, Codable       | Hashable, Codable       |
        | Equatable, Identifiable | Equatable, Identifiable |

      Examples: Collections
        | declares                                  | checks                                    |
        | Sequence, Collection                      | Collection                                |
        | Collection, RandomAccessCollection        | RandomAccessCollection                    |
        | RandomAccessCollection, MutableCollection | RandomAccessCollection, MutableCollection |
        | BidirectionalCollection, StringProtocol   | StringProtocol                            |

      Examples: Numbers
        | declares                         | checks                           |
        | AdditiveArithmetic, Numeric      | Numeric                          |
        | Numeric, FloatingPoint           | FloatingPoint                    |
        | SignedInteger, FixedWidthInteger | SignedInteger, FixedWidthInteger |

      Examples: The kit's own protocols
        | declares                            | checks                              |
        | Equatable, Semigroup, Monoid        | Equatable, Monoid                   |
        | Equatable, CommutativeMonoid, Group | Equatable, CommutativeMonoid, Group |
        | Equatable, Monoid, Ring             | Equatable, Monoid, Ring             |

    Scenario: The tests follow the kit's order, not the order of the names
      Given a type that declares "Codable, Comparable, Hashable"
      Then the macro and discovery both write the checks "Hashable, Comparable, Codable"

  Rule: Some protocols count only together, or bring in another

    # `Strideable` needs steps to check with, `IteratorProtocol` a sequence to iterate, and most `CaseIterable` types
    # only want to list their cases. You can call these three checks yourself. A `Strideable` type is always
    # `Comparable`.
    Scenario Outline: `<declares>` gives <checks>
      Given a type that declares "<declares>"
      Then the macro and discovery both write the checks "<checks>"

      Examples: Encodable and Decodable are Codable only as a pair
        | declares                        | checks             |
        | Equatable, Encodable, Decodable | Equatable, Codable |
        | Equatable, Encodable            | Equatable          |
        | Equatable, Decodable            | Equatable          |

      Examples: Three protocols never get a check written for them
        | declares                   | checks               |
        | Strideable                 | Comparable           |
        | Strideable, Hashable       | Hashable, Comparable |
        | Sequence, IteratorProtocol | Sequence             |
        | CaseIterable, Hashable     | Hashable             |
        | CaseIterable               | none                 |

    # Swift makes this enum RawRepresentable, but only the name `String` shows it. You can call
    # `checkRawRepresentablePropertyLaws` yourself.
    Scenario: An enum with raw values gets no check for being RawRepresentable
      Given the type declared as:
        """swift
        enum Size: String, Codable {
          case small, large
        }
        """
      Then the macro and discovery both write the checks "Codable"

    # A type is `SetAlgebra` only if it is `Equatable`, a `FixedWidthInteger` type is also `Hashable`, and so on. Only
    # `Strideable` brings in what it implies. Should the others?
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/133
    @undecided
    Scenario Outline: A type that declares only `<declares>` isn't checked for `<implied>`
      Given a type that declares "<declares>"
      Then the macro and discovery both write the checks "<declares>"

      Examples:
        | declares          | implied    |
        | SetAlgebra        | Equatable  |
        | FixedWidthInteger | Hashable   |
        | StringProtocol    | Comparable |

  Rule: Discovery reads the whole target, and the macro only the declaration it is attached to

    Scenario: A protocol declared in another file counts for discovery only
      Given the type declared as:
        """swift
        struct Order {
          let id: Int
        }
        """
      And the source file "Order+Identifiable.swift":
        """swift
        extension Order: Identifiable {}
        """
      Then discovery writes these checks:
        | type  | checks       |
        | Order | Identifiable |
      But the macro writes no check, and warns "Type has no recognized stdlib protocol conformance"

    # `Basket` is Equatable only if its items are. Check it by hand with an item type of your choice, such as
    # `Basket<Int>` (PRD, §4.4).
    Scenario: A conformance with a condition gets no check
      Given the source file:
        """swift
        struct Basket<Item> {
          let items: [Item]
        }

        extension Basket: Equatable where Item: Equatable {}
        """
      Then discovery writes no check
      And the generated file names only the types "Basket"

    # A type in `#if` gets no suite, and nothing says that it was left out. Should discovery read it, or report it?
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/131
    @undecided
    Scenario: A type inside `#if` is left out without a word
      Given the source file:
        """swift
        struct Price: Equatable {
          let cents: Int
        }

        #if os(macOS)
        struct Window: Equatable {
          let width: Int
        }
        #endif
        """
      Then discovery writes these checks:
        | type  | checks    |
        | Price | Equatable |
      And the generated file names only the types "Price"

  Rule: A protocol counts however it is written

    # Both spellings mean what the plain names mean. Today neither is recognized, and the type gets no check.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/124
    @wip
    Scenario Outline: `<written>` gets <checks>
      Given the type declared as:
        """swift
        struct Price: <written> {
          let cents: Int
        }
        """
      Then the macro and discovery both write the checks "<checks>"

      Examples:
        | written            | checks            |
        | Swift.Hashable     | Hashable          |
        | Hashable & Codable | Hashable, Codable |

    # Swift asks for `@retroactive` when the type and the protocol both come from other packages. Today this gets no
    # check, though the same line without `@retroactive` does.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/124
    @wip
    Scenario: `@retroactive Identifiable` gets Identifiable
      Given the target depends on the module Core, which has the source file:
        """swift
        public struct Token: Sendable {
          public let id: Int
        }
        """
      And the source file:
        """swift
        extension Token: @retroactive Identifiable {}
        """
      Then discovery writes these checks:
        | type  | checks       |
        | Token | Identifiable |

    # Today `User` gets no check. Discovery reads `Entity` too and could follow it, as it does to learn whether a type
    # is Sendable. The macro can't. Should discovery?
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/132
    @undecided
    Scenario: A protocol of your own that refines Hashable brings in no check
      Given the source file:
        """swift
        protocol Entity: Hashable {}

        struct User: Entity {
          let id: Int
        }
        """
      Then discovery writes no check
      And the generated file names only the types "User"

  Rule: No check is written that can't compile

    # `checkCodablePropertyLaws` compares values, so it needs Equatable, and so do the others here. An enum such as
    # `Size` above is Equatable without saying so. The macro does write these checks, with a warning: an extension it
    # can't see may add Equatable.
    Scenario Outline: A type that is <protocol> but not Equatable gets no <protocol> check
      Given a type that declares "<protocol>"
      Then discovery writes no check
      And the generated file names only the types "Sample"

      Examples:
        | protocol         |
        | Codable          |
        | RawRepresentable |
        | Monoid           |

    Scenario: A type that isn't Equatable keeps the checks that don't compare it
      Given the source file:
        """swift
        struct Settings: Codable, Identifiable {
          let id: Int
        }
        """
      Then the generated file has these lines together:
        """
        // Settings — Sources/Demo/Demo.swift:1 (primary)
        // Left out: no `Equatable` conformance found — the check for Codable compares values
        """
      And discovery writes these checks:
        | type     | checks       |
        | Settings | Identifiable |

    Scenario: Equatable can come from an extension, a protocol of your own or a superclass
      Given the source file:
        """swift
        struct Settings: Codable {
          let volume: Int
        }

        extension Settings: Hashable {}

        protocol Entity: Equatable {}

        struct User: Entity, Codable {
          let id: Int
        }

        class Shape: Equatable, @unchecked Sendable {
          static func == (first: Shape, second: Shape) -> Bool { first === second }
        }

        final class Circle: Shape, Codable, @unchecked Sendable {}
        """
      Then discovery writes these checks:
        | type     | checks            |
        | Circle   | Codable           |
        | Settings | Hashable, Codable |
        | Shape    | Equatable         |
        | User     | Codable           |

    Scenario: The macro warns, because it can't see an extension
      Given the type declared as:
        """swift
        struct Settings: Codable {
          let volume: Int
        }
        """
      Then the macro's warning about Settings says "Settings doesn't declare Equatable, which the check for Codable needs."

    # Without the `gen()` it would get another warning, which names Sendable already. Discovery skips a class without a
    # `gen()` and keeps one like this, as skipped_types.feature shows.
    Scenario: The macro warns about a class that doesn't say it is Sendable
      Given the type declared as:
        """swift
        final class Counter: Equatable {
          static func == (left: Counter, right: Counter) -> Bool { true }
          static func gen() -> Generator<Counter, some SendableSequenceType> { Gen.always(Counter()) }
        }
        """
      Then the macro's warning about Counter says "Counter is a class that doesn't declare Sendable, which every check needs."

    # Nothing says what `Tag` is. The PRD (§4.4) says to check such types by hand, as `Tagged<Int>`.
    Scenario: A generic type gets no check
      Given the type declared as:
        """swift
        struct Tagged<Tag>: Equatable {
          let value: Int
        }
        """
      Then the macro and discovery both write the checks "none"
      And the generated file names only the types "Tagged"

    Scenario: A type inside a generic type gets no check
      Given the source file:
        """swift
        struct Basket<Item> {
          enum Label: Equatable {
            case gift, sale
          }
        }
        """
      Then discovery writes no check
      And the generated file names only the types "Basket, Basket.Label"

    # `Group` here is the target's own protocol, not the kit's. Today `Team` also gets `checkGroupPropertyLaws`, which
    # doesn't compile.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/125
    @wip
    Scenario: A protocol of your own isn't taken for the kit's protocol of the same name
      Given the source file:
        """swift
        protocol Group {
          var members: [String] { get }
        }

        struct Team: Group, Equatable {
          let members: [String]
        }
        """
      Then discovery writes these checks:
        | type | checks    |
        | Team | Equatable |
