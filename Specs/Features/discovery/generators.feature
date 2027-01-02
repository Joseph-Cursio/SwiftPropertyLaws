Feature: What a generated test draws its values from
  A law is tried on many values of your type, and a generator makes them. When you write no generator yourself, one is
  worked out from the type's declaration, by `swift package propertylawcheck discover` for a whole target and by
  `@PropertyLawSuite` for the one type it is on (docs/Protocols/SwiftPropertyLaws PRD.md, §5.7).

  # "Discovery" is the plugin and "the macro" is `@PropertyLawSuite`. Both write the same line unless a scenario says
  # otherwise. no_generator.feature has the types they can't make, and type_names.feature how a name is looked up.

  Rule: A struct is made from a value for each of its stored properties

    Scenario Outline: A property of type <type>
      Given the source file:
        """swift
        struct Item: Equatable { let value: <type> }
        """
      Then discovery and the macro both make Item from:
        """
        <values>.map { Item(value: $0) }
        """

      Examples:
        | type          | values                                                                                           |
        | Int           | Gen<Int>.int()                                                                                   |
        | String        | Gen<Character>.letterOrNumber.string(of: 0...8)                                                  |
        | Double        | Gen<Double>.double(in: -1_000_000...1_000_000)                                                   |
        | UUID          | Gen<UUID>.uuid()                                                                                 |
        | Int?          | Gen<Int>.int().optional                                                                          |
        | [Int]         | Gen<Int>.int().array(of: 0...8)                                                                  |
        | Set<Int>      | Gen<Int>.int().set(ofAtMost: 0...8)                                                              |
        | [String: Int] | zip(Gen<Character>.letterOrNumber.string(of: 0...8), Gen<Int>.int()).dictionary(ofAtMost: 0...8) |

    Scenario: A struct that stores nothing has only one value
      Given the source file:
        """swift
        struct AllOrders: Equatable {}
        """
      Then discovery and the macro both make AllOrders from:
        """
        Gen.always(AllOrders())
        """

    Scenario: Two properties that share one written type
      Given the source file:
        """swift
        struct Point: Equatable { let x, y: Int }
        """
      Then discovery and the macro both make Point from:
        """
        zip(Gen<Int>.int(), Gen<Int>.int()).map { Point(x: $0.0, y: $0.1) }
        """

    # If the value doesn't show the type, there is no generator. See no_generator.feature.
    Scenario Outline: A property whose type isn't written has the type of its value, as <value> shows
      Given the source file:
        """swift
        struct Settings: Equatable { var retries = <value> }
        """
      Then discovery and the macro both make Settings from:
        """
        <values>.map { Settings(retries: $0) }
        """
      And neither discovery nor the macro makes every Settings the same

      Examples:
        | value   | values                                          |
        | 3       | Gen<Int>.int()                                  |
        | -0.5    | Gen<Double>.double(in: -1_000_000...1_000_000)  |
        | "three" | Gen<Character>.letterOrNumber.string(of: 0...8) |
        | [Int]() | Gen<Int>.int().array(of: 0...8)                 |
        | UUID()  | Gen<UUID>.uuid()                                |
        | 60 * 60 | Gen<Int>.int()                                  |

    Scenario: A property wrapper can choose another type than the value shows
      The macro sees only `Circle`, so it can't tell.

      Given the source file:
        """swift
        @propertyWrapper
        struct Rounded: Equatable {
            var wrappedValue: Float
        }
        struct Circle: Equatable { @Rounded var radius = 2.5 }
        """
      Then discovery makes Circle from:
        """
        Gen<Float>.float(in: -1_000_000...1_000_000).map { Circle(radius: $0) }
        """
      But the macro can't make Circle
      And the macro's warning about Circle says "property `radius` is written without its type"

    Scenario: A value that is the case of an enum
      Given the source file:
        """swift
        enum Status: CaseIterable { case open, closed }
        struct Shop: Equatable { var status = Status.open }
        """
      Then discovery makes Shop from:
        """
        Gen<Status?>.element(of: Status.allCases).compactMap { $0 }.map { Shop(status: $0) }
        """

    # Should text hold more? No law is tried on a space, a line break, punctuation or an accented letter. A wider
    # generator exists, but changing the plain one changes generated files.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/139
    @undecided
    Scenario: Text is up to 8 letters and digits, and nothing else
      Given the source file:
        """swift
        struct Tag: Codable, Equatable { let text: String }
        """
      Then discovery and the macro both make Tag from:
        """
        Gen<Character>.letterOrNumber.string(of: 0...8).map { Tag(text: $0) }
        """

  Rule: A type that adds is made from integers small enough to add

    `Gen<Int>.int()` draws from every Int. Two of those soon add up to more than an Int holds, and `+` then stops the
    whole test run. `boundedForArithmetic()` draws numbers small enough to multiply three of them.

    # Counter is the example in the documentation of `Monoid`.
    Scenario: The numbers in a type that adds are small enough to add
      Given the source file:
        """swift
        struct Counter: Monoid, Equatable {
            var count: Int
            static let identity = Counter(count: 0)
            static func combine(_ left: Counter, _ right: Counter) -> Counter {
                Counter(count: left.count + right.count)
            }
        }
        """
      Then discovery and the macro both make Counter from:
        """
        Gen<Int>.boundedForArithmetic().map { Counter(count: $0) }
        """

    # `max` and `|` make a Semilattice, and `+` never does. Floating-point numbers don't stop the run when they get too
    # large. The default `<` of a Strideable type subtracts.
    Scenario Outline: A type that is <protocols>
      Given the source file:
        """swift
        struct Amount: <protocols> { let value: <type> }
        """
      Then discovery and the macro both make Amount from:
        """
        <values>.map { Amount(value: $0) }
        """

      Examples:
        | protocols                      | type   | values                                           |
        | AdditiveArithmetic             | Int    | Gen<Int>.boundedForArithmetic()                  |
        | Hashable, SignedNumeric        | Int8   | Gen<Int8>.boundedForArithmetic()                 |
        | UnsignedInteger                | UInt64 | Gen<UInt64>.boundedForArithmetic()               |
        | Equatable, Ring                | [Int]  | Gen<Int>.boundedForArithmetic().array(of: 0...8) |
        | Strideable                     | Int?   | Gen<Int>.boundedForArithmetic().optional         |
        | Equatable, Group               | Double | Gen<Double>.double(in: -1_000_000...1_000_000)   |
        | Equatable, Comparable          | Int    | Gen<Int>.int()                                   |
        | Equatable, Monoid, Semilattice | Int    | Gen<Int>.int()                                   |
        | BinaryFloatingPoint            | UInt32 | Gen<UInt32>.uint32()                             |

    Scenario: The conformance is in an extension
      Given the source file "Score.swift":
        """swift
        struct Score: Equatable { let points: Int }
        """
      And the source file "Score+Monoid.swift":
        """swift
        extension Score: Monoid {
            static let identity = Score(points: 0)
            static func combine(_ left: Score, _ right: Score) -> Score { Score(points: left.points + right.points) }
        }
        """
      Then discovery makes Score from:
        """
        Gen<Int>.boundedForArithmetic().map { Score(points: $0) }
        """

    Scenario: What a type that adds is made of is added too
      Given the source file:
        """swift
        struct Line: Equatable { let amount: Int }
        struct Basket: Semigroup, Equatable {
            let line: Line
            static func combine(_ left: Basket, _ right: Basket) -> Basket {
                Basket(line: Line(amount: left.line.amount + right.line.amount))
            }
        }
        """
      Then discovery makes Basket from:
        """
        Gen<Int>.boundedForArithmetic().map { Line(amount: $0) }.map { Basket(line: $0) }
        """
      And discovery makes Line from:
        """
        Gen<Int>.int().map { Line(amount: $0) }
        """

    Scenario: A type that holds one that adds
      Price may do arithmetic in its `==`, which the laws of Receipt call. The number of the receipt is never added.

      Given the source file:
        """swift
        struct Price: AdditiveArithmetic {
            let cents: Int
            static let zero = Price(cents: 0)
            static func + (left: Price, right: Price) -> Price { Price(cents: left.cents + right.cents) }
            static func - (left: Price, right: Price) -> Price { Price(cents: left.cents - right.cents) }
        }
        struct Receipt: Equatable { let number: Int; let total: Price }
        """
      Then discovery makes Receipt from:
        """
        zip(Gen<Int>.int(), Gen<Int>.boundedForArithmetic().map { Price(cents: $0) })
        .map { Receipt(number: $0.0, total: $0.1) }
        """

  Rule: A struct with its own `init` is made through that

    Scenario Outline: <case>
      Given the source file:
        """swift
        struct Money: Equatable {
            let amounts: [Int]
            <first>
            <second>
        }
        """
      Then discovery and the macro both make Money from:
        """
        <generator>
        """

      Examples:
        | case                                                                 | first                                    | second                                        | generator                                                |
        | The first is used when it can be                                     | init(cents: Int) { amounts = [cents] }   | init(text: String) { amounts = [text.count] } | Gen<Int>.int().map { Money(cents: $0) }                  |
        | One that can return nil is passed over                               | init?(text: String) { return nil }       | init(cents: Int) { amounts = [cents] }        | Gen<Int>.int().map { Money(cents: $0) }                  |
        | One that takes an array comes before one that takes a single element | init(coin: Int) { amounts = [coin] }     | init(coins: [Int]) { amounts = coins }        | Gen<Int>.int().array(of: 0...8).map { Money(coins: $0) } |
        | An argument with no label                                            | init(_ cents: Int) { amounts = [cents] } | init(text: String) { amounts = [text.count] } | Gen<Int>.int().map { Money($0) }                         |

  Rule: An enum is made from its cases

    Scenario Outline: <case>
      Given the source file:
        """swift
        enum Payment: <conformances> { <cases> }
        """
      Then discovery and the macro both make Payment from:
        """
        <generator>
        """

      Examples:
        | case                        | conformances            | cases                        | generator                                                                                                      |
        | One that lists its cases    | CaseIterable, Equatable | case cash, card              | Gen<Payment?>.element(of: Payment.allCases).compactMap { $0 }                                                  |
        | A case that carries a value | Equatable               | case cash, card(number: Int) | Gen.oneOf(Gen.always(Payment.cash).eraseToAny(), Gen<Int>.int().map { Payment.card(number: $0) }.eraseToAny()) |
        | Cases with a raw value      | String, Equatable       | case cash, card              | Gen.oneOf(Gen.always(Payment.cash).eraseToAny(), Gen.always(Payment.card).eraseToAny())                        |

  Rule: Your own `static func gen()` comes before all of these

    Scenario Outline: A `gen()` in <type> is used, though values could be made without it
      Given the source file:
        """swift
        <declaration> {
            <contents>
            static func gen() -> Generator<<type>, some SendableSequenceType> { Gen.always(<value>) }
        }
        """
      Then discovery and the macro both make <type> from:
        """
        <type>.gen()
        """

      Examples:
        | type   | declaration                          | contents       | value            |
        | Money  | struct Money: Equatable              | let cents: Int | Money(cents: 99) |
        | Status | enum Status: CaseIterable, Equatable | case on, off   | Status.on        |

    Scenario: One in an extension is found by discovery, but not by the macro
      Discovery reads every file of the target. The macro sees only the type it is on, so for the macro `gen()` belongs
      in the type itself.

      Given the source file "Money.swift":
        """swift
        struct Money: Equatable { let cents: Int }
        """
      And the source file "Money+Generator.swift":
        """swift
        extension Money {
            static func gen() -> Generator<Money, some SendableSequenceType> {
                Gen<Int>.int(in: 0...500).map { Money(cents: $0) }
            }
        }
        """
      Then discovery makes Money from:
        """
        Money.gen()
        """
      And the macro makes Money from:
        """
        Gen<Int>.int().map { Money(cents: $0) }
        """

    # The test calls `Money.gen()`, which doesn't compile: "missing argument for parameter 'upTo' in call". A private
    # `gen()` is taken for yours too, and can't be called either.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/141
    @wip
    Scenario: A `gen` that needs an argument isn't used
      Given the source file:
        """swift
        struct Money: Equatable {
            let cents: Int
            static func gen(upTo limit: Int) -> Generator<Money, some SendableSequenceType> {
                Gen<Int>.int(in: 0...limit).map { Money(cents: $0) }
            }
        }
        """
      Then discovery and the macro both make Money from:
        """
        Gen<Int>.int().map { Money(cents: $0) }
        """

  Rule: Discovery can also make the types a type is made of

    Scenario: An order holds a customer
      The macro on Order knows nothing of Customer but its name. A `gen()` in Order's body is what it needs.

      Given the source file:
        """swift
        struct Customer: Equatable { let name: String }
        struct Order: Equatable { let customer: Customer }
        """
      Then discovery makes Order from:
        """
        Gen<Character>.letterOrNumber.string(of: 0...8).map { Customer(name: $0) }.map { Order(customer: $0) }
        """
      And the macro can't make Order

    Scenario: A folder holds folders
      A folder is made by a function that calls itself, for folders a few levels deep. Discovery writes that function to
      the file too.

      Given the source file:
        """swift
        struct Folder: Equatable { let name: String; let subfolders: [Folder] }
        """
      Then the generated file declares every function its generators call

    Scenario: A folder holds folders under another name
      Given the source file:
        """swift
        typealias Subfolders = [Folder]
        struct Folder: Equatable { let name: String; let subfolders: Subfolders }
        """
      Then the generated file declares every function its generators call

    Scenario: A person has teams, and a team has people
      Given the source file:
        """swift
        struct Person: Equatable { let teams: [Team] }
        struct Team: Equatable { let members: [Person] }
        """
      Then what discovery makes Person from uses no undeclared variable
      And what discovery makes Team from uses no undeclared variable
      And the generated file declares every function its generators call

    Scenario: A folder holds items, and an item can be a folder
      Given the source file:
        """swift
        struct Folder: Equatable, Sendable { let items: [Item] }
        enum Item: Equatable { case file(Int); case folder(Folder) }
        """
      Then what discovery makes Folder from uses no undeclared variable
      And what discovery makes Item from uses no undeclared variable
      And the generated file declares every function its generators call

    Scenario: A chicken comes from an egg, and an egg from a chicken
      No value of either could ever be finished, so discovery makes neither.

      Given the source file:
        """swift
        indirect enum Chicken: Equatable { case hatched(Egg) }
        indirect enum Egg: Equatable { case laid(Chicken) }
        """
      Then discovery can't make Chicken
      And discovery can't make Egg
