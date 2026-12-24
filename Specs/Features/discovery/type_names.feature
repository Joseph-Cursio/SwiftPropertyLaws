Feature: Which type a name in a declaration means
  A property says `Address`, and several types may be called that. Discovery reads the name as Swift does. When it can't
  tell what a name means, the type gets no generator, rather than one that makes something else
  (docs/Protocols/SwiftPropertyLaws PRD.md, §5.7).

  # "Discovery" is `swift package propertylawcheck discover`. `@PropertyLawSuite` sees one type at a time, so for it a
  # name is a built-in type or nothing.

  Rule: The nearest type of that name is the one, from the inside out

    Scenario: A nested type comes before one at the top level
      Given the source file:
        """swift
        struct Address: Equatable { let city: String }

        struct Parcel: Equatable {
            struct Address: Equatable { let locker: Int }
            let address: Address
        }

        struct Customer: Equatable { let address: Address }
        """
      Then discovery makes Parcel from:
        """
        Gen<Int>.int().map { Parcel.Address(locker: $0) }.map { Parcel(address: $0) }
        """
      And discovery makes Customer from:
        """
        Gen<Character>.letterOrNumber.string(of: 0...8).map { Address(city: $0) }.map { Customer(address: $0) }
        """

    Scenario Outline: From inside `Shop.Order`, <name> is <meaning>
      Given the source file:
        """swift
        enum Shop {
            struct Item: Equatable { let code: Int; enum Size { case small } }
            struct Order: Equatable { let content: <name> }
        }
        """
      Then discovery makes Shop.Order from:
        """
        <generator>.map { Shop.Order(content: $0) }
        """

      Examples:
        | name      | meaning          | generator                                  |
        | Item      | `Shop.Item`      | Gen<Int>.int().map { Shop.Item(code: $0) } |
        | Item.Size | `Shop.Item.Size` | Gen.always(Shop.Item.Size.small)           |

    Scenario: A type nested somewhere else is not used
      `Symbol` can't mean `Document.Symbol` outside `Document`. It must come from a library discovery hasn't read.

      Given the source file:
        """swift
        import Drawing
        struct Document { struct Symbol { let id: Int } }
        struct Legend: Equatable { let symbol: Symbol }
        """
      Then discovery can't make Legend

    # Built-in names are tried first, so `Data` is taken for Foundation's. The file doesn't compile: "cannot convert
    # value of type 'Data' to expected argument type 'Response.Data'".
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/147
    @wip
    Scenario: Your own type comes before one of Foundation's
      Given the source file:
        """swift
        struct Response: Equatable {
            struct Data: Equatable { let code: Int }
            let data: Data
        }
        """
      Then discovery makes Response from:
        """
        Gen<Int>.int().map { Response.Data(code: $0) }.map { Response(data: $0) }
        """

  Rule: A typealias means the type it stands for

    Scenario Outline: An alias for <type>
      Given the source file "Names.swift":
        """swift
        typealias Contents = <type>
        """
      And the source file "Box.swift":
        """swift
        struct Box: Equatable { let contents: Contents }
        """
      Then discovery makes Box from:
        """
        <generator>.map { Box(contents: $0) }
        """

      Examples:
        | type  | generator                       |
        | Int   | Gen<Int>.int()                  |
        | [Int] | Gen<Int>.int().array(of: 0...8) |

    # Only an alias at the top level is read. Here `ID` is taken for the struct, and the file doesn't compile: "cannot
    # convert value of type 'ID' to expected argument type 'Account.ID'". Without the struct, Account gets no generator.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/148
    @wip
    Scenario: An alias inside the type
      Given the source file:
        """swift
        struct ID: Equatable { let number: Int }

        struct Account: Equatable {
            typealias ID = String
            let id: ID
        }
        """
      Then discovery makes Account from:
        """
        Gen<Character>.letterOrNumber.string(of: 0...8).map { Account(id: $0) }
        """

    Scenario Outline: `<name>` is the built-in type, module name and all
      Given the source file:
        """swift
        struct Item: Equatable { let value: <name> }
        """
      Then discovery and the macro both make Item from:
        """
        <generator>.map { Item(value: $0) }
        """

      Examples:
        | name            | generator        |
        | Swift.Int       | Gen<Int>.int()   |
        | Foundation.UUID | Gen<UUID>.uuid() |

  Rule: A type from another module

    Scenario: Your target's type hides a dependency's of the same name
      The dependency's Node is Hashable and Comparable. Yours is only Equatable, and is checked as that.

      Given the target depends on the module Markup, which has the source file:
        """swift
        public enum Node: Hashable, Comparable { case text(String) }
        """
      And the source file:
        """swift
        struct Node: Equatable { let name: String }
        """
      Then discovery writes these checks:
        | type | checks    |
        | Node | Equatable |
      And discovery makes Node from:
        """
        Gen<Character>.letterOrNumber.string(of: 0...8).map { Node(name: $0) }
        """

    # The generator is right, but the file doesn't import Shop, so it doesn't compile: "cannot find 'Price' in scope".
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/149
    @wip
    Scenario: A property of a dependency's type
      Given the target depends on the module Shop, which has the source file:
        """swift
        public struct Price: Equatable, Sendable {
            public let cents: Int
            public init(cents: Int) { self.cents = cents }
        }
        """
      And the source file:
        """swift
        import Shop
        struct Order: Equatable { let price: Price }
        """
      Then discovery makes Order from:
        """
        Gen<Int>.int().map { Price(cents: $0) }.map { Order(price: $0) }
        """
      And the generated file imports Shop

    # Swift writes this Price an `init(cents:)` that only Shop can call. The test calls it all the same, and doesn't
    # compile, even with Shop imported.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/149
    @wip
    Scenario: A dependency's type without a public `init`
      Given the target depends on the module Shop, which has the source file:
        """swift
        public struct Price: Equatable, Sendable { public let cents: Int }
        """
      And the source file:
        """swift
        import Shop
        struct Order: Equatable { let price: Price }
        """
      Then discovery can't make Order
