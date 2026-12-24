Feature: Checking a type that combines its values
  Adding two scores, merging two edits and joining two lists all combine two values into one. `Semigroup`, `Monoid`,
  `CommutativeMonoid`, `Semilattice`, `Group` and `Ring` say what such a type promises, and each has a law check. With a few
  values the check can try every combination of them, and then it says that a law holds for them all, not only that no
  random try broke it.

  Rule: A protocol's check runs its own laws after the ones it inherits

    Scenario: A Group also keeps the laws of Semigroup and Monoid
      Given the type:
        """swift
        struct ClockHour: Group, Equatable {
            let hour: Int

            static let identity = Self(hour: 0)

            static func combine(_ left: Self, _ right: Self) -> Self {
                Self(hour: (left.hour + right.hour) % 12)
            }

            static func inverse(_ value: Self) -> Self {
                Self(hour: (12 - value.hour) % 12)
            }
        }
        """
      And a value made from every number from 0 to 11
      When the Group laws are checked
      Then every law holds in every case there is:
        | law                            | cases |
        | Semigroup.combineAssociativity | 1728  |
        | Monoid.combineLeftIdentity     | 12    |
        | Monoid.combineRightIdentity    | 12    |
        | Group.combineLeftInverse       | 12    |
        | Group.combineRightInverse      | 12    |

    Scenario: The inherited laws can be left out
      Given the type:
        """swift
        struct ClockHour: Group, Equatable {
            let hour: Int

            static let identity = Self(hour: 0)

            static func combine(_ left: Self, _ right: Self) -> Self {
                Self(hour: (left.hour + right.hour) % 12)
            }

            static func inverse(_ value: Self) -> Self {
                Self(hour: (12 - value.hour) % 12)
            }
        }
        """
      And a value made from every number from 0 to 11
      When the Group laws are checked without the inherited ones
      Then every law holds in every case there is:
        | law                       | cases |
        | Group.combineLeftInverse  | 12    |
        | Group.combineRightInverse | 12    |

    Scenario: A Semilattice also keeps the laws of CommutativeMonoid
      Given the type:
        """swift
        struct HighScore: Semilattice, Equatable {
            let points: Int

            static let identity = Self(points: 0)

            static func combine(_ left: Self, _ right: Self) -> Self {
                Self(points: max(left.points, right.points))
            }
        }
        """
      And a value made from every number from 0 to 9
      When the Semilattice laws are checked
      Then every law holds in every case there is:
        | law                                    | cases |
        | Semigroup.combineAssociativity         | 1000  |
        | Monoid.combineLeftIdentity             | 10    |
        | Monoid.combineRightIdentity            | 10    |
        | CommutativeMonoid.combineCommutativity | 100   |
        | Semilattice.combineIdempotence         | 10    |

    # The last digit of an ISBN-10 is worked out modulo 11.
    Scenario: A Ring has two ways to combine, and eleven laws of its own
      Given the type:
        """swift
        struct CheckDigit: Ring, Equatable {
            let digit: Int

            static let zero = Self(digit: 0)
            static let one = Self(digit: 1)

            static func add(_ left: Self, _ right: Self) -> Self {
                Self(digit: (left.digit + right.digit) % 11)
            }

            static func multiply(_ left: Self, _ right: Self) -> Self {
                Self(digit: (left.digit * right.digit) % 11)
            }

            static func negate(_ value: Self) -> Self {
                Self(digit: (11 - value.digit) % 11)
            }
        }
        """
      And a value made from every number from 0 to 10
      When the Ring laws are checked
      Then every law holds in every case there is:
        | law                        | cases |
        | Ring.addAssociativity      | 1331  |
        | Ring.addCommutativity      | 121   |
        | Ring.addLeftIdentity       | 11    |
        | Ring.addRightIdentity      | 11    |
        | Ring.addLeftInverse        | 11    |
        | Ring.addRightInverse       | 11    |
        | Ring.multiplyAssociativity | 1331  |
        | Ring.multiplyLeftIdentity  | 11    |
        | Ring.multiplyRightIdentity | 11    |
        | Ring.leftDistributivity    | 1331  |
        | Ring.rightDistributivity   | 1331  |

  Rule: A type that promises too much fails the laws it breaks

    Scenario: An average of averages depends on which two are combined first
      Given the type:
        """swift
        struct AverageRating: Semigroup, Equatable {
            let stars: Int

            static func combine(_ left: Self, _ right: Self) -> Self {
                Self(stars: (left.stars + right.stars) / 2)
            }
        }
        """
      And a value made from every number from 0 to 5
      When the Semigroup laws are checked
      Then the check throws, naming these laws:
        | law                            | tier   |
        | Semigroup.combineAssociativity | Strict |
      And the counterexample to "Semigroup.combineAssociativity" mentions "x = AverageRating(stars: 0), y = AverageRating(stars: 0), z = AverageRating(stars: 2); combine(combine(x, y), z) = AverageRating(stars: 1), combine(x, combine(y, z)) = AverageRating(stars: 0)"

    Scenario: Subtraction breaks two laws at once
      Given the type:
        """swift
        struct StockLevel: Monoid, Equatable {
            let units: Int

            static let identity = Self(units: 0)

            static func combine(_ left: Self, _ right: Self) -> Self {
                Self(units: left.units - right.units)
            }
        }
        """
      And a value made from every number from 0 to 5
      When the Monoid laws are checked
      Then the check throws, naming these laws:
        | law                            | tier   |
        | Semigroup.combineAssociativity | Strict |
        | Monoid.combineLeftIdentity     | Strict |
      And the counterexample to "Monoid.combineLeftIdentity" mentions "x = StockLevel(units: 1); combine(.identity, x) = StockLevel(units: -1), expected x"

    Scenario: When the last edit wins, the order matters
      Given the type:
        """swift
        struct LatestEdit: CommutativeMonoid, Equatable {
            let version: Int

            static let identity = Self(version: 0)

            static func combine(_ left: Self, _ right: Self) -> Self {
                right == identity ? left : right
            }
        }
        """
      And a value made from every number from 0 to 5
      When the CommutativeMonoid laws are checked
      Then the check throws, naming these laws:
        | law                                    | tier   |
        | CommutativeMonoid.combineCommutativity | Strict |
      And the counterexample to "CommutativeMonoid.combineCommutativity" mentions "x = LatestEdit(version: 1), y = LatestEdit(version: 2); combine(x, y) = LatestEdit(version: 2), combine(y, x) = LatestEdit(version: 1)"

    Scenario: Adding up likes counts them again when the same data is merged twice
      Given the type:
        """swift
        struct LikeCount: Semilattice, Equatable {
            let likes: Int

            static let identity = Self(likes: 0)

            static func combine(_ left: Self, _ right: Self) -> Self {
                Self(likes: left.likes + right.likes)
            }
        }
        """
      And a value made from every number from 0 to 5
      When the Semilattice laws are checked
      Then the check throws, naming these laws:
        | law                            | tier   |
        | Semilattice.combineIdempotence | Strict |
      And the counterexample to "Semilattice.combineIdempotence" mentions "x = LikeCount(likes: 1); combine(x, x) = LikeCount(likes: 2), expected x"

  # A card holds 49 stamps at most, but a mistake in the code turns more than 49 into 48. It shows in 2 of the 17,576 ways
  # to combine three cards of up to 25 stamps.
  Rule: Trying every combination finds a mistake that random values can miss

    # Which cards are drawn depends on the seed, and here it is a fixed one.
    Scenario: A hundred random tries miss it
      Given the type:
        """swift
        struct StampCard: Semigroup, Equatable {
            let stamps: Int

            static func combine(_ left: Self, _ right: Self) -> Self {
                let total = left.stamps + right.stamps
                return Self(stamps: total > 49 ? 48 : total)
            }
        }
        """
      And values made from random numbers from 0 to 25
      And a budget of 100 trials
      When the Semigroup laws are checked
      Then the check throws nothing

    Scenario: Every combination is tried, and the first that fails is reported
      Given the type:
        """swift
        struct StampCard: Semigroup, Equatable {
            let stamps: Int

            static func combine(_ left: Self, _ right: Self) -> Self {
                let total = left.stamps + right.stamps
                return Self(stamps: total > 49 ? 48 : total)
            }
        }
        """
      And a value made from every number from 0 to 25
      When the Semigroup laws are checked
      Then the check throws, naming these laws:
        | law                            | tier   |
        | Semigroup.combineAssociativity | Strict |
      And the counterexample to "Semigroup.combineAssociativity" mentions "x = StampCard(stamps: 1), y = StampCard(stamps: 25), z = StampCard(stamps: 25); combine(combine(x, y), z) = StampCard(stamps: 48), combine(x, combine(y, z)) = StampCard(stamps: 49)"
