Feature: A check also runs the laws its protocol inherits
  `Hashable` refines `Equatable`, so a hashable type has to keep Equatable's laws too. One call checks both, and you
  can ask for the protocol's own laws alone (README, "What it covers").

  Rule: The inherited laws run first, then the protocol's own

    Scenario Outline: Checking <protocol> on <type>
      Given a budget of 50 trials
      When the <protocol> laws are checked on the standard type <type>
      Then the laws checked are "<laws>"

      Examples:
        | protocol               | type  | laws                                                                                                      |
        | Hashable               | Int   | 4 Equatable, 3 Hashable                                                                                   |
        | Comparable             | Int   | 4 Equatable, 5 Comparable                                                                                 |
        | Strideable             | Int   | 4 Equatable, 5 Comparable, 4 Strideable                                                                   |
        | Sequence               | [Int] | 2 IteratorProtocol, 3 Sequence                                                                            |
        | Collection             | [Int] | 2 IteratorProtocol, 3 Sequence, 3 Collection                                                              |
        | RandomAccessCollection | [Int] | 2 IteratorProtocol, 3 Sequence, 3 Collection, 3 BidirectionalCollection, 3 RandomAccessCollection        |
        | SignedInteger          | Int   | 5 AdditiveArithmetic, 6 Numeric, 16 BinaryInteger, 4 SignedNumeric, 1 SignedInteger                       |

    Scenario Outline: Checking <protocol> on <type> without the inherited laws
      Given a budget of 50 trials
      When the <protocol> laws are checked on the standard type <type> without the inherited ones
      Then the laws checked are "<laws>"

      Examples:
        | protocol   | type  | laws         |
        | Hashable   | Int   | 3 Hashable   |
        | Strideable | Int   | 4 Strideable |
        | Collection | [Int] | 3 Collection |

    # The README and the PRD (§4.3) say that a check runs the laws of what its protocol extends. An integer type is also
    # Equatable, Hashable, Comparable and Strideable, and none of their laws run. Should they?
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/169
    @undecided
    Scenario: An integer check runs no Equatable, Hashable, Comparable or Strideable law
      Given a budget of 50 trials
      When the FixedWidthInteger laws are checked on the standard type Int
      Then the laws checked are "5 AdditiveArithmetic, 6 Numeric, 16 BinaryInteger, 9 FixedWidthInteger"

  Rule: An inherited law that fails is named as its own protocol's

    Scenario: A Hashable check finds a broken ==
      A missing reading is NaN, which doesn't equal itself.

      Given the type:
        """swift
        struct SensorReading: Hashable {
            let celsius: Double

            init(raw: Int) {
                celsius = raw < 0 ? .nan : Double(raw) / 2
            }
        }
        """
      And a value made from every number from -1 to 3
      When the Hashable laws are checked
      Then the check throws, naming these laws:
        | law                   | tier   |
        | Equatable.reflexivity | Strict |

    Scenario: Without the inherited laws, the broken == isn't found
      Given the type:
        """swift
        struct SensorReading: Hashable {
            let celsius: Double

            init(raw: Int) {
                celsius = raw < 0 ? .nan : Double(raw) / 2
            }
        }
        """
      And a value made from every number from -1 to 3
      When the Hashable laws are checked without the inherited ones
      Then the check throws nothing
      And no law is warned about

  Rule: An inherited law that fails is treated like any other

    Scenario: The IteratorProtocol check warns once
      This iterator starts again after it has returned nil.

      Given the type:
        """swift
        struct TurnOrder: Sequence {
            let players: Int

            func makeIterator() -> Turns { Turns(players: players) }
        }

        struct Turns: IteratorProtocol {
            let players: Int
            var turn = 0

            mutating func next() -> Int? {
                turn = (turn + 1) % (players + 1)
                return turn == 0 ? nil : turn
            }
        }
        """
      And values made from random numbers from 2 to 6
      When the IteratorProtocol laws are checked
      Then the check only warns about these laws:
        | law                                   | tier         |
        | IteratorProtocol.terminationStability | Conventional |

    # Each level of inheritance records the same failure again: the Sequence check warns twice, and a
    # RandomAccessCollection check would warn five times.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/164
    @wip
    Scenario: The Sequence check warns once too
      Given the type:
        """swift
        struct TurnOrder: Sequence {
            let players: Int

            func makeIterator() -> Turns { Turns(players: players) }
        }

        struct Turns: IteratorProtocol {
            let players: Int
            var turn = 0

            mutating func next() -> Int? {
                turn = (turn + 1) % (players + 1)
                return turn == 0 ? nil : turn
            }
        }
        """
      And values made from random numbers from 2 to 6
      When the Sequence laws are checked
      Then the check only warns about these laws:
        | law                                   | tier         |
        | IteratorProtocol.terminationStability | Conventional |

    # The check throws, as asked. It also warns that enforcement is `.default`, and says to pass `.strict`.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/164
    @wip
    Scenario: With strict enforcement, an inherited law that throws isn't warned about as well
      Given the type:
        """swift
        struct TurnOrder: Sequence {
            let players: Int

            func makeIterator() -> Turns { Turns(players: players) }
        }

        struct Turns: IteratorProtocol {
            let players: Int
            var turn = 0

            mutating func next() -> Int? {
                turn = (turn + 1) % (players + 1)
                return turn == 0 ? nil : turn
            }
        }
        """
      And values made from random numbers from 2 to 6
      And strict enforcement
      When the Sequence laws are checked
      Then the check throws, naming these laws:
        | law                                   | tier         |
        | IteratorProtocol.terminationStability | Conventional |
      And no law is warned about

    Scenario: A strict Comparable check names a Conventional law beside the Strict ones
      The `<` here is written as `<=`.

      Given the type:
        """swift
        struct QueueTicket: Strideable {
            let number: Int

            static func < (left: Self, right: Self) -> Bool {
                left.number <= right.number
            }

            func distance(to other: Self) -> Int { other.number - number }
            func advanced(by steps: Int) -> Self { Self(number: number + steps) }
        }
        """
      And values made from random numbers from 1 to 5
      And strict enforcement
      When the Comparable laws are checked
      Then the check throws, naming these laws:
        | law                            | tier         |
        | Comparable.irreflexivity       | Strict       |
        | Comparable.totality            | Conventional |
        | Comparable.operatorConsistency | Strict       |

    # The error leaves out Comparable.totality, which is only warned about. The README says that every tier throws under
    # strict enforcement.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/164
    @wip
    Scenario: A strict Strideable check names the same laws
      Given the type:
        """swift
        struct QueueTicket: Strideable {
            let number: Int

            static func < (left: Self, right: Self) -> Bool {
                left.number <= right.number
            }

            func distance(to other: Self) -> Int { other.number - number }
            func advanced(by steps: Int) -> Self { Self(number: number + steps) }
        }
        """
      And values made from random numbers from 1 to 5
      And strict enforcement
      When the Strideable laws are checked
      Then the check throws, naming these laws:
        | law                            | tier         |
        | Comparable.irreflexivity       | Strict       |
        | Comparable.totality            | Conventional |
        | Comparable.operatorConsistency | Strict       |
