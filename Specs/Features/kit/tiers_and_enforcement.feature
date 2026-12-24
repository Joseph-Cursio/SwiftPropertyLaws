Feature: A law's tier decides what its failure does to your test
  Every law has a tier. A Strict law must hold for any correct type, so its failure throws and your test fails. A
  Conventional law usually holds, and a Heuristic one is only a hint, so their failures are warnings, unless you ask
  for strict enforcement (README, "Strictness tiers").

  # Swift Testing has no warnings before Swift 6.3. There, "only warned about" is recorded as an error, which fails the
  # test although the check throws nothing.

  Rule: By default, only a Strict law's failure throws

    Scenario: Strict: equal prices with different hashes
      Two prices are equal when they agree in whole dollars, but the hash Swift writes uses every cent. A `Set` could
      hold both.

      Given the type:
        """swift
        struct Price: Hashable {
            let cents: Int

            static func == (left: Self, right: Self) -> Bool {
                left.cents / 100 == right.cents / 100
            }
        }
        """
      And a value made from every number from 0 to 5
      When the Hashable laws are checked
      Then the check throws, naming these laws:
        | law                          | tier   |
        | Hashable.equalityConsistency | Strict |
      And no law is warned about

    Scenario: Conventional: an id that is new each time it is read
      Given the type:
        """swift
        struct PackingItem: Identifiable {
            let number: Int

            var id: UUID { UUID() }
        }
        """
      And values made from random numbers from 1 to 50
      When the Identifiable laws are checked
      Then the check only warns about these laws:
        | law                      | tier         |
        | Identifiable.idStability | Conventional |

    Scenario: Heuristic: every value has the same hash
      Swift allows this, but it makes a `Set` or a `Dictionary` slow.

      Given the type:
        """swift
        struct Parcel: Hashable {
            let number: Int

            func hash(into hasher: inout Hasher) {
                hasher.combine("parcel")
            }
        }
        """
      And values made from random numbers from 1 to 1000
      And a budget of 100 trials
      When the Hashable laws are checked
      Then the check only warns about these laws:
        | law                   | tier      |
        | Hashable.distribution | Heuristic |

    Scenario: The results a check returns still say which law failed
      Given the type:
        """swift
        struct PackingItem: Identifiable {
            let number: Int

            var id: UUID { UUID() }
        }
        """
      And values made from random numbers from 1 to 50
      When the Identifiable laws are checked
      Then the check returns these results:
        | law                      | result |
        | Identifiable.idStability | failed |

    Scenario: When laws of two tiers fail, the error names only the Strict ones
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
      And a value made from every number from 1 to 3
      When the Comparable laws are checked
      Then the check throws, naming these laws:
        | law                            | tier   |
        | Comparable.irreflexivity       | Strict |
        | Comparable.operatorConsistency | Strict |
      And the check also warns about these laws:
        | law                 | tier         |
        | Comparable.totality | Conventional |

  Rule: With strict enforcement, a failure at any tier throws

    Scenario: A Conventional law
      Given the type:
        """swift
        struct PackingItem: Identifiable {
            let number: Int

            var id: UUID { UUID() }
        }
        """
      And values made from random numbers from 1 to 50
      And strict enforcement
      When the Identifiable laws are checked
      Then the check throws, naming these laws:
        | law                      | tier         |
        | Identifiable.idStability | Conventional |
      And no law is warned about

    Scenario: A Heuristic law
      Given the type:
        """swift
        struct Parcel: Hashable {
            let number: Int

            func hash(into hasher: inout Hasher) {
                hasher.combine("parcel")
            }
        }
        """
      And values made from random numbers from 1 to 1000
      And a budget of 100 trials
      And strict enforcement
      When the Hashable laws are checked
      Then the check throws, naming these laws:
        | law                   | tier      |
        | Hashable.distribution | Heuristic |
      And no law is warned about

  Rule: A check that tested nothing should not look like a pass

    Scenario Outline: A budget of <trials> trials fails, whatever the type
      Given the type:
        """swift
        struct Price: Hashable {
            let cents: Int

            static func == (left: Self, right: Self) -> Bool {
                left.cents / 100 == right.cents / 100
            }
        }
        """
      And values made from random numbers from 0 to 500
      And a budget of <trials> trials
      When the Equatable laws are checked
      Then the check throws, naming these laws:
        | law                           | tier   |
        | Equatable.reflexivity         | Strict |
        | Equatable.symmetry            | Strict |
        | Equatable.transitivity        | Strict |
        | Equatable.negationConsistency | Strict |
      And the counterexample to "Equatable.symmetry" is "the budget asks for <trials> trials, so this law was not checked; a budget needs at least one trial"

      Examples:
        | trials |
        | 0      |
        | -1     |

    # The report on this failure says "this pass tested nothing". It also says to replay with a seed of zeros, which
    # nobody chose and no trial used.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/165
    @wip
    Scenario: The report on a law that never ran doesn't call it a pass or offer a seed
      Given the type:
        """swift
        struct Price: Hashable {
            let cents: Int

            static func == (left: Self, right: Self) -> Bool {
                left.cents / 100 == right.cents / 100
            }
        }
        """
      And values made from random numbers from 0 to 500
      And a budget of 0 trials
      And no seed is chosen
      When the Equatable laws are checked
      Then the report on "Equatable.transitivity" doesn't mention "this pass tested nothing"
      And the report on "Equatable.transitivity" doesn't mention "Replay with seed"

    # Transitivity only says something when x == y and y == z. No trial drew such values, so it was never tested, but it
    # passes and nothing is printed. The laws for sort comparators fail in the same case. Should this one warn?
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/178
    @undecided
    Scenario: A law whose condition never held passes without a word
      This `==` is not transitive: 20 equals 21 and 21 equals 22, but 20 doesn't equal 22.

      Given the type:
        """swift
        struct RoomTemperature: Equatable {
            let degrees: Int

            static func == (left: Self, right: Self) -> Bool {
                abs(left.degrees - right.degrees) <= 1
            }
        }
        """
      And values made from random numbers from -1000 to 1000
      And a budget of 100 trials
      When the Equatable laws are checked
      Then the check throws nothing
      And no law is warned about
      And the condition of "Equatable.transitivity" held in 0 of 100 trials
