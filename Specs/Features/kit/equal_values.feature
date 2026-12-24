Feature: Laws that test nothing until two values are equal
  "Equal values have equal hashes" says nothing about two values that differ. Drawn from a wide range, two values are
  almost never equal, so a broken type can pass 1000 trials. This is how that looks, and the three ways out: a narrower
  range, a short list tried in full, or more comparisons between the values already drawn.

  Rule: A wide range hides a broken type

    Scenario: Prices equal by the dollar but hashed by the cent pass when drawn from a wide range
      Given the type:
        """swift
        struct Price: Hashable {
            let cents: Int

            static func == (left: Self, right: Self) -> Bool {
                left.cents / 100 == right.cents / 100
            }
        }
        """
      And values made from random numbers from -1000000 to 1000000
      When the Hashable laws are checked without the inherited ones
      Then the check throws nothing
      And each law's result is:
        | law                             | result | trials | applied |
        | Hashable.equalityConsistency    | passes | 1000   | 0       |
        | Hashable.stabilityWithinProcess | passes | 1000   | always  |
        | Hashable.distribution           | passes | 1000   | always  |

    # The result counts how often the law's condition held, but a passing check prints nothing. The comparator checks warn
    # when a law was never tested. Should these laws?
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/178
    @undecided
    Scenario: A law that was never tested passes without a warning
      Given the type:
        """swift
        struct Reading: Equatable {
            let degrees: Int

            static func == (left: Self, right: Self) -> Bool {
                abs(left.degrees - right.degrees) <= 1
            }
        }
        """
      And values made from random numbers from 0 to 100000
      When the Equatable laws are checked
      Then the check throws nothing
      And no law is warned about
      And each law's result is:
        | law                           | result | applied |
        | Equatable.reflexivity         | passes | always  |
        | Equatable.symmetry            | passes | always  |
        | Equatable.transitivity        | passes | 0       |
        | Equatable.negationConsistency | passes | always  |

  Rule: A narrower range finds the mistake if the values that show it are still in it

    Scenario: The same prices drawn from three dollars' worth fail
      Given the type:
        """swift
        struct Price: Hashable {
            let cents: Int

            static func == (left: Self, right: Self) -> Bool {
                left.cents / 100 == right.cents / 100
            }
        }
        """
      And values made from random numbers from 0 to 299
      When the Hashable laws are checked
      Then the check throws, naming these laws:
        | law                          | tier   |
        | Hashable.equalityConsistency | Strict |

    Scenario: An order that ignores the sign passes when no number is negative
      Given the type:
        """swift
        struct Adjustment: Comparable {
            let cents: Int

            static func < (left: Self, right: Self) -> Bool {
                abs(left.cents) < abs(right.cents)
            }
        }
        """
      And values made from random numbers from 0 to 50
      When the Comparable laws are checked
      Then the check throws nothing

    Scenario: The same order fails once a number and its negative can both be drawn
      Given the type:
        """swift
        struct Adjustment: Comparable {
            let cents: Int

            static func < (left: Self, right: Self) -> Bool {
                abs(left.cents) < abs(right.cents)
            }
        }
        """
      And values made from random numbers from -50 to 50
      When the Comparable laws are checked
      Then the check throws, naming these laws:
        | law                     | tier   |
        | Comparable.antisymmetry | Strict |

  Rule: Trying every pair of a short list finds the mistake every time

    Scenario: Prices from -3 to 3 cents are enough
      Given the type:
        """swift
        struct Price: Hashable {
            let cents: Int

            static func == (left: Self, right: Self) -> Bool {
                left.cents / 100 == right.cents / 100
            }
        }
        """
      And a value made from every number from -3 to 3
      When the Hashable laws are checked
      Then the check throws, naming these laws:
        | law                          | tier   |
        | Hashable.equalityConsistency | Strict |
      And the counterexample to "Hashable.equalityConsistency" mentions "x = Price(cents: -3), y = Price(cents: -2)"

    Scenario: Readings that are equal within one degree fail at 0, 1 and 2
      Given the type:
        """swift
        struct Reading: Equatable {
            let degrees: Int

            static func == (left: Self, right: Self) -> Bool {
                abs(left.degrees - right.degrees) <= 1
            }
        }
        """
      And a value made from every number from 0 to 200
      When the Equatable laws are checked
      Then the check throws, naming these laws:
        | law                    | tier   |
        | Equatable.transitivity | Strict |
      And each law's result is:
        | law                    | result | covered        |
        | Equatable.transitivity | fails  | 204 of 8120601 |
      And the counterexample to "Equatable.transitivity" mentions "Reading(degrees: 0), y = Reading(degrees: 1), z = Reading(degrees: 2)"

  Rule: Comparing the draws with each other finds equal values that never met in one trial

    Scenario: Every pair of 1000 draws finds the prices the trials missed
      Given the type:
        """swift
        struct Price: Hashable {
            let cents: Int

            static func == (left: Self, right: Self) -> Bool {
                left.cents / 100 == right.cents / 100
            }
        }
        """
      And values made from random numbers from -1000000 to 1000000
      And every pair of draws compared
      When the Hashable laws are checked
      Then the check throws, naming these laws:
        | law                          | tier   |
        | Hashable.equalityConsistency | Strict |

    # These numbers are never negative, so this order is a correct one and nothing fails.
    Scenario: Only the laws that need equal values compare more pairs
      Given the type:
        """swift
        struct Adjustment: Comparable {
            let cents: Int

            static func < (left: Self, right: Self) -> Bool {
                abs(left.cents) < abs(right.cents)
            }
        }
        """
      And values made from random numbers from 0 to 1000000000
      And a budget of 100 trials
      And every pair of draws compared
      When the Comparable laws are checked
      Then each law's result is:
        | law                            | result | trials | pairs compared |
        | Equatable.reflexivity          | passes | 100    | none           |
        | Equatable.symmetry             | passes | 100    | none           |
        | Equatable.transitivity         | passes | 100    | 4950           |
        | Equatable.negationConsistency  | passes | 100    | none           |
        | Comparable.irreflexivity       | passes | 100    | none           |
        | Comparable.antisymmetry        | passes | 100    | 4950           |
        | Comparable.transitivity        | passes | 100    | none           |
        | Comparable.totality            | passes | 100    | none           |
        | Comparable.operatorConsistency | passes | 100    | none           |

    Scenario: Each draw can be compared with only the last few before it, for fewer pairs
      Given the type:
        """swift
        struct Adjustment: Comparable {
            let cents: Int

            static func < (left: Self, right: Self) -> Bool {
                abs(left.cents) < abs(right.cents)
            }
        }
        """
      And values made from random numbers from 0 to 1000000000
      And a budget of 100 trials
      And each draw compared with the 32 before it
      When the Comparable laws are checked without the inherited ones
      Then each law's result is:
        | law                            | result | pairs compared |
        | Comparable.irreflexivity       | passes | none           |
        | Comparable.antisymmetry        | passes | 2672           |
        | Comparable.transitivity        | passes | none           |
        | Comparable.totality            | passes | none           |
        | Comparable.operatorConsistency | passes | none           |

  Rule: Comparing a value with itself needs no luck

    Scenario: A < written as <= is caught at any range
      Given the type:
        """swift
        struct Score: Comparable {
            let points: Int

            static func < (left: Self, right: Self) -> Bool {
                left.points <= right.points
            }
        }
        """
      And values made from random numbers from -1000000 to 1000000
      When the Comparable laws are checked
      Then the check throws, naming these laws:
        | law                      | tier   |
        | Comparable.irreflexivity | Strict |
      And the counterexample to "Comparable.irreflexivity" mentions "x < x evaluated to true"
