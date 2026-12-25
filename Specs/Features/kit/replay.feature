Feature: Running a failure again
  A check draws its values at random, from a seed. When a law fails, the error gives the seed, and the same seed draws
  the same values again. A counterexample can also be made smaller, if you say how
  (docs/Protocols/SwiftPropertyLaws PRD.md, §4.6).

  # These scenarios start from a fixed seed, so the drawn values and the trial they fail in are always the same.

  Rule: The error says what to run again

    Scenario: A law checked on random values gives its seed
      Given the type:
        """swift
        struct StockCount: Equatable {
            let units: Int

            static func == (left: Self, right: Self) -> Bool {
                left.units == right.units && left.units < 1_000
            }
        }
        """
      And values made from random numbers from 0 to 2000
      When the Equatable laws are checked
      Then the report on "Equatable.reflexivity" reads:
        """
        ✗ Equatable.reflexivity  [Strict, 3 trials]
          Counterexample: x = StockCount(units: 1010); x == x evaluated to false
          Replay with seed: FXxKf7l5N5655eQcbUdYv+sRMRO7SdCUk/1ZZrj+6NY=
          (Empirical evidence, not a proof.)
        """

    Scenario: A law checked on every value of a list needs no seed
      Given the type:
        """swift
        struct StockCount: Equatable {
            let units: Int

            static func == (left: Self, right: Self) -> Bool {
                left.units == right.units && left.units < 1_000
            }
        }
        """
      And a value made from every number from 998 to 1002
      When the Equatable laws are checked
      Then the report on "Equatable.reflexivity" reads:
        """
        ✗ Equatable.reflexivity  [Strict, failed at case 3 of 5]
          Counterexample: value=StockCount(units: 1000) — x = StockCount(units: 1000); x == x evaluated to false
          Deterministic walk — replays from the space, not a seed.
          (Empirical evidence, not a proof.)
        """

    Scenario: The seed in the error finds the same failure again
      Given the type:
        """swift
        struct StockCount: Equatable {
            let units: Int

            static func == (left: Self, right: Self) -> Bool {
                left.units == right.units && left.units < 1_000
            }
        }
        """
      And values made from random numbers from 0 to 2000
      And no seed is chosen
      When the Equatable laws are checked
      And the Equatable laws are checked again with the seed the error gives
      Then the law "Equatable.reflexivity" fails as it did before, in the same trial

    Scenario: A seed of zeros finds a failure like any other
      Zeros are an easy seed to type, but the generator can't start from them. The check starts from a fixed seed of its
      own, and the error gives that one.

      Given the type:
        """swift
        struct StockCount: Equatable {
            let units: Int

            static func == (left: Self, right: Self) -> Bool {
                left.units == right.units && left.units < 1_000
            }
        }
        """
      And values made from random numbers from 0 to 2047
      And the seed is all zeros
      When the Equatable laws are checked
      Then the report on "Equatable.reflexivity" reads:
        """
        ✗ Equatable.reflexivity  [Strict, 1 trials]
          Counterexample: x = StockCount(units: 1231); x == x evaluated to false
          Replay with seed: r80dezmoIOL0Zbmhap54bk9FCYAYXcQG7IFMcqi4i/g=
          (Empirical evidence, not a proof.)
        """

  Rule: A seed recorded somewhere else can be refused

    A result also records the backend and the Swift version its seed was used with. Give them back with the seed, and
    the check runs only if they still match. The replay can accept a difference.

    Scenario Outline: Recorded with <recorded>, it refuses to run
      Given the type:
        """swift
        struct StockCount: Equatable {
            let units: Int

            static func == (left: Self, right: Self) -> Bool {
                left.units == right.units && left.units < 1_000
            }
        }
        """
      And values made from random numbers from 0 to 2000
      And the seed was recorded with <recorded>
      When the Equatable laws are checked
      Then the check refuses to run, as these differ: "<difference>"

      Examples:
        | recorded              | difference   |
        | another backend       | backend      |
        | another Swift version | swiftVersion |

    Scenario Outline: Recorded with <recorded>, it runs if the replay accepts any <accepted>
      Given the type:
        """swift
        struct StockCount: Equatable {
            let units: Int

            static func == (left: Self, right: Self) -> Bool {
                left.units == right.units && left.units < 1_000
            }
        }
        """
      And values made from random numbers from 0 to 2000
      And the seed was recorded with <recorded>
      And the replay accepts any <accepted>
      When the Equatable laws are checked
      Then the check throws, naming these laws:
        | law                   | tier   |
        | Equatable.reflexivity | Strict |

      Examples:
        | recorded              | accepted      |
        | another backend       | backend       |
        | another Swift version | Swift version |

    # The README says a stored seed "doesn't silently re-roll a different test". It still can when the generator or the
    # kit's version has changed, or Swift from 6.3 to 6.4: none of that is recorded. Should it be?
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/168
    @undecided
    Scenario: A changed generator isn't noticed
      The seed failed on numbers up to 2000. The same seed on numbers up to 500 can't find that failure, and nothing
      says that the two checks differ.

      Given the type:
        """swift
        struct StockCount: Equatable {
            let units: Int

            static func == (left: Self, right: Self) -> Bool {
                left.units == right.units && left.units < 1_000
            }
        }
        """
      And values made from random numbers from 0 to 2000
      When the Equatable laws are checked
      And the Equatable laws are checked again with the seed and environment the error gives, on values made from random numbers from 0 to 500
      Then the check throws nothing
      And no law is warned about

  Rule: A counterexample gets smaller only if you say how

    Scenario: Without a way to shrink it, it is reported as drawn
      Given the type:
        """swift
        struct StockCount: Equatable {
            let units: Int

            static func == (left: Self, right: Self) -> Bool {
                left.units == right.units && left.units < 1_000
            }
        }
        """
      And values made from random numbers from 0 to 1000000
      When the Equatable laws are checked
      Then the counterexample to "Equatable.reflexivity" is "x = StockCount(units: 258897); x == x evaluated to false"

    Scenario: With one, the smallest failing value it finds is reported
      Given the type:
        """swift
        struct StockCount: Equatable {
            let units: Int

            static func == (left: Self, right: Self) -> Bool {
                left.units == right.units && left.units < 1_000
            }
        }
        """
      And values made from random numbers from 0 to 1000000
      When the Equatable laws are checked, trying smaller numbers after a failure
      Then the counterexample to "Equatable.reflexivity" is "x = StockCount(units: 1000); x == x evaluated to false"
      And the first counterexample to "Equatable.reflexivity" was "x = StockCount(units: 258897); x == x evaluated to false"

  Rule: The result of a law with a condition says in how many trials the condition held

    Transitivity, for one, only says something when x == y and y == z.

    Scenario: Transitivity's condition held in two of the three trials it took to fail
      Given the type:
        """swift
        struct RoomTemperature: Equatable {
            let degrees: Int

            static func == (left: Self, right: Self) -> Bool {
                abs(left.degrees - right.degrees) <= 1
            }
        }
        """
      And values made from random numbers from 18 to 22
      When the Equatable laws are checked
      Then the condition of "Equatable.transitivity" held in 2 of 3 trials

    # The runs on smaller values are counted too, so the result says 4 of 3.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/166
    @wip
    Scenario: Trying smaller values doesn't change how often a law's condition held
      Given the type:
        """swift
        struct RoomTemperature: Equatable {
            let degrees: Int

            static func == (left: Self, right: Self) -> Bool {
                abs(left.degrees - right.degrees) <= 1
            }
        }
        """
      And values made from random numbers from 18 to 22
      When the Equatable laws are checked, trying smaller numbers after a failure
      Then the condition of "Equatable.transitivity" held in 2 of 3 trials
