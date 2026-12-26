Feature: What the laws of equality, hashing and ordering catch
  A law check reports a broken `==`, hash, `<` or `id` by the laws it breaks. Each example here is one small mistake,
  with every law that reports it, so a reader of a failure can work back to the mistake. A type with `samples` is
  checked on those values, in every combination.

  Rule: A wrong == is reported by every law it breaks, and no other

    Scenario Outline: An == that <mistake>
      Given the type:
        """swift
        struct <type>: Equatable {
            let grams: Int

            static func == (left: Self, right: Self) -> Bool {
                <comparison>
            }
        }
        """
      And a value made from every number from 0 to 3
      When the Equatable laws are checked
      Then the broken laws are "<broken laws>"

      Examples:
        | mistake                          | type              | comparison                                  | broken laws                               |
        | leaves a value unequal to itself | FilledParcel      | left.grams > 0 && left.grams == right.grams | Equatable.reflexivity                     |
        | compares with >                  | HeavierParcel     | left.grams > right.grams                    | Equatable.reflexivity, Equatable.symmetry |
        | compares with >=                 | HeavyEnoughParcel | left.grams >= right.grams                   | Equatable.symmetry                        |
        | allows a small difference        | SimilarParcel     | abs(left.grams - right.grams) <= 1          | Equatable.transitivity                    |

    # `!=` isn't a requirement of `Equatable`, so generic code calls `!(a == b)` and never this one. The PRD (§4.3)
    # lists a law that compares the two, `Equatable.negationConsistency`, but only an == whose answer changes from one call
    # to the next can break it. Should it still be listed?
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/180
    @undecided
    Scenario: A != that disagrees with == is not noticed
      Given the type:
        """swift
        struct MislabelledParcel: Equatable {
            let grams: Int

            static func == (left: Self, right: Self) -> Bool {
                left.grams == right.grams
            }

            static func != (_: Self, _: Self) -> Bool {
                true
            }
        }
        """
      And a value made from every number from 0 to 3
      When the Equatable laws are checked
      Then no law is broken

  Rule: A hash must agree with ==, stay the same, and not be the same for every value

    Scenario: An == that ignores case, with a hash that doesn't
      Given the type:
        """swift
        struct CustomerEmail: Hashable, Sampled {
            static let samples = [Self(text: "ana@example.com"), Self(text: "Ana@Example.com")]

            let text: String

            static func == (left: Self, right: Self) -> Bool {
                left.text.lowercased() == right.text.lowercased()
            }
        }
        """
      When the Hashable laws are checked
      Then the broken laws are:
        | law                          | tier   | the check |
        | Hashable.equalityConsistency | Strict | throws    |

    Scenario: A hash that is different each time
      Given the type:
        """swift
        struct LoginToken: Hashable, Sampled {
            static let samples = [Self(number: 1)]

            let number: Int

            func hash(into hasher: inout Hasher) {
                hasher.combine(UUID())
            }
        }
        """
      When the Hashable laws are checked
      Then the broken laws are:
        | law                             | tier         | the check |
        | Hashable.equalityConsistency    | Strict       | throws    |
        | Hashable.stabilityWithinProcess | Conventional | warns     |

    Scenario: A hash that is the same for every value
      Given the type:
        """swift
        struct ShelfPosition: Hashable {
            let row: Int

            func hash(into hasher: inout Hasher) {
                hasher.combine(0)
            }
        }
        """
      And values made from random numbers from 0 to 1000
      When the Hashable laws are checked
      Then the broken laws are:
        | law                   | tier      | the check |
        | Hashable.distribution | Heuristic | warns     |

    # The law compares the number of different hashes with the number of trials, not with the number of different
    # values. Three values can't give more than three hashes, so no enum this small can pass 1000 trials.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/179
    @wip
    Scenario: A correct enum with three cases passes
      Given the type:
        """swift
        enum ParcelStatus: CaseIterable {
            case packed, sent, delivered
        }
        """
      And values made from random numbers from 0 to 2
      When the Hashable laws are checked
      Then no law is broken

  Rule: A wrong < is reported by every law it breaks, and no other

    Scenario Outline: A < that <mistake>
      Given the type:
        """swift
        struct <type>: Comparable {
            let due: Int

            static func < (left: Self, right: Self) -> Bool {
                <comparison>
            }
        }
        """
      And a value made from every number from <first> to <last>
      When the Comparable laws are checked
      Then the broken laws are "<broken laws>"

      Examples:
        | mistake                               | type       | comparison                          | first | last | broken laws                                                                   |
        | is written as <=                      | EarlyTask  | left.due <= right.due               | 0     | 3    | Comparable.irreflexivity, Comparable.operatorConsistency, Comparable.totality |
        | leaves two different values unordered | SmallTask  | abs(left.due) < abs(right.due)      | -3    | 3    | Comparable.antisymmetry                                                       |
        | goes round in a circle                | WeeklyTask | (right.due - left.due + 3) % 3 == 1 | 0     | 2    | Comparable.transitivity                                                       |

    Scenario: A > that disagrees with <
      Given the type:
        """swift
        struct ReversibleTask: Comparable {
            let due: Int

            static func < (left: Self, right: Self) -> Bool {
                left.due < right.due
            }

            static func > (left: Self, right: Self) -> Bool {
                left.due >= right.due
            }
        }
        """
      And a value made from every number from 0 to 3
      When the Comparable laws are checked
      Then the broken laws are "Comparable.operatorConsistency"

    Scenario: Doubles with a NaN among them
      NaN is not equal to itself, and is neither above nor below any number.

      Given the value:
        """swift
        let sensorReadings: [Double] = [0, 1.5, .nan]
        """
      When the Comparable laws are checked on the elements of sensorReadings
      Then the broken laws are:
        | law                   | tier         | the check |
        | Comparable.totality   | Conventional | warns     |
        | Equatable.reflexivity | Strict       | throws    |

  Rule: An id must be the same each time it is read

    Scenario: An id made anew on every read
      Given the type:
        """swift
        struct ShopVisitor: Identifiable, Sampled {
            static let samples = [Self(name: "Ana")]

            let name: String

            var id: UUID {
                UUID()
            }
        }
        """
      When the Identifiable laws are checked
      Then the broken laws are:
        | law                      | tier         | the check |
        | Identifiable.idStability | Conventional | warns     |
