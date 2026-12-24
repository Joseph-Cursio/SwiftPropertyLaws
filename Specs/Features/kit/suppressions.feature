Feature: Accepting a law your type doesn't keep
  Sometimes a law fails on purpose: a missing sensor reading is NaN, and NaN never equals itself. A suppression says
  so, for one law and one check, and gives the reason. `.skip` doesn't run the law. `.intentionalViolation` runs it and
  expects it to fail (README, "Suppressions").

  Rule: A skipped law isn't run, and the others are

    Scenario: Its result gives the reason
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
      And the law "Equatable.reflexivity" is skipped because "a missing reading is NaN"
      When the Equatable laws are checked
      Then the check throws nothing
      And no law is warned about
      And the check returns these results:
        | law                           | result                             |
        | Equatable.reflexivity         | skipped: a missing reading is NaN  |
        | Equatable.symmetry            | passed                             |
        | Equatable.transitivity        | passed                             |
        | Equatable.negationConsistency | passed                             |
      And the law "Equatable.reflexivity" ran 0 trials

    Scenario: Skipping one law doesn't hide the failure of another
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
      And the law "Equatable.reflexivity" is skipped because "checked elsewhere"
      When the Hashable laws are checked
      Then the check throws, naming these laws:
        | law                          | tier   |
        | Hashable.equalityConsistency | Strict |

  Rule: An intentional violation is run, and its failure is expected

    Scenario: The result gives the reason and the counterexample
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
      And the law "Equatable.reflexivity" is an intentional violation because "a missing reading is NaN"
      When the Equatable laws are checked
      Then the check throws nothing
      And no law is warned about
      And the check returns these results:
        | law                           | result                                        |
        | Equatable.reflexivity         | expected violation: a missing reading is NaN  |
        | Equatable.symmetry            | passed                                        |
        | Equatable.transitivity        | passed                                        |
        | Equatable.negationConsistency | passed                                        |
      And the counterexample to "Equatable.reflexivity" mentions "x = SensorReading(celsius: nan); x == x evaluated to false"

  Rule: Both hold under strict enforcement and for inherited laws

    Scenario Outline: A law that is <accepted> doesn't fail a strict check
      Given the type:
        """swift
        struct PackingItem: Identifiable {
            let number: Int

            var id: UUID { UUID() }
        }
        """
      And values made from random numbers from 1 to 50
      And strict enforcement
      And the law "Identifiable.idStability" is <accepted> because "items are only shown once"
      When the Identifiable laws are checked
      Then the check throws nothing
      And no law is warned about

      Examples:
        | accepted                 |
        | skipped                  |
        | an intentional violation |

    Scenario Outline: A law that Hashable inherits from Equatable can be <accepted>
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
      And the law "Equatable.reflexivity" is <accepted> because "a missing reading is NaN"
      When the Hashable laws are checked
      Then the check throws nothing
      And no law is warned about

      Examples:
        | accepted                 |
        | skipped                  |
        | an intentional violation |

  Rule: A suppression that does nothing isn't reported

    # Swift Testing's withKnownIssue fails a test when its issue no longer happens. Here nothing says that the
    # suppression can go, and it would hide the next failure of the same law.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/167
    @undecided
    Scenario: The law it expects to fail passes
      These readings are all there, so none is NaN.

      Given the type:
        """swift
        struct SensorReading: Hashable {
            let celsius: Double

            init(raw: Int) {
                celsius = raw < 0 ? .nan : Double(raw) / 2
            }
        }
        """
      And a value made from every number from 0 to 3
      And the law "Equatable.reflexivity" is an intentional violation because "a missing reading is NaN"
      When the Equatable laws are checked
      Then the check throws nothing
      And no law is warned about
      And the check returns these results:
        | law                           | result |
        | Equatable.reflexivity         | passed |
        | Equatable.symmetry            | passed |
        | Equatable.transitivity        | passed |
        | Equatable.negationConsistency | passed |

    # A law can be named by hand, so its name can be misspelled. The kit has a list of its own laws, but doesn't look
    # the name up.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/167
    @undecided
    Scenario: It names a law that doesn't exist
      Given the type:
        """swift
        struct SensorReading: Hashable {
            let celsius: Double

            init(raw: Int) {
                celsius = raw < 0 ? .nan : Double(raw) / 2
            }
        }
        """
      And a value made from every number from 0 to 3
      And the law "Equatable.reflexivty" is skipped because "a missing reading is NaN"
      When the Equatable laws are checked
      Then the check throws nothing
      And no law is warned about
      And the check returns these results:
        | law                           | result |
        | Equatable.reflexivity         | passed |
        | Equatable.symmetry            | passed |
        | Equatable.transitivity        | passed |
        | Equatable.negationConsistency | passed |
