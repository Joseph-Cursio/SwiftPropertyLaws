Feature: What the laws of numbers catch
  Money and other amounts often conform to `AdditiveArithmetic`, whose laws find arithmetic that loses something.
  Floating-point numbers have laws of their own, because rounding breaks the exact ones.

  Rule: Adding and subtracting must be exact

    Scenario Outline: An amount that <mistake>
      Given the type:
        """swift
        struct <type>: AdditiveArithmetic {
            static let zero = Self(cents: 0)

            let cents: Int

            static func + (left: Self, right: Self) -> Self {
                Self(cents: <sum>)
            }

            static func - (left: Self, right: Self) -> Self {
                Self(cents: <difference>)
            }
        }
        """
      And values made from random numbers from -1000 to 1000
      When the AdditiveArithmetic laws are checked
      Then the broken laws are "<broken laws>"

      Examples:
        | mistake               | type         | sum                                | difference                       | broken laws                                                                                                              |
        | never goes below zero | RefundTotal  | left.cents + right.cents           | max(0, left.cents - right.cents) | AdditiveArithmetic.subtractionInverse                                                                                    |
        | rounds each sum       | RoundedTotal | (left.cents + right.cents) / 5 * 5 | left.cents - right.cents         | AdditiveArithmetic.additionAssociativity, AdditiveArithmetic.subtractionInverse, AdditiveArithmetic.zeroAdditiveIdentity |

  Rule: Floating-point numbers are checked by the FloatingPoint laws

    Scenario: Doubles pass, with infinity and NaN among them
      Given the value:
        """swift
        let measuredWeights = [0, 0.1, -2.5, .infinity, .nan]
        """
      When the FloatingPoint laws are checked on the elements of measuredWeights
      Then no law is broken

    Scenario: The laws of exact arithmetic report rounding
      Given the value:
        """swift
        let measuredLengths = [0.1, 0.2, 0.3]
        """
      When the AdditiveArithmetic laws are checked on the elements of measuredLengths
      Then the broken laws are "AdditiveArithmetic.additionAssociativity, AdditiveArithmetic.subtractionInverse"

  Rule: A suppression can name every law

    # The kit's names for two laws are cut short, `.binaryFloatingPoint(.radix)` and `.stringProtocol(.utf)`, so a
    # suppression that uses one matches nothing and the law still runs.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/190
    @wip
    Scenario: Each BinaryFloatingPoint law can be suppressed by its name
      Given the value:
        """swift
        let measuredWeights = [0, 0.1, -2.5, .infinity, .nan]
        """
      When the BinaryFloatingPoint laws are checked on the elements of measuredWeights
      Then a suppression can name every law that ran

    # The other of the two.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/190
    @wip
    Scenario: Each StringProtocol law can be suppressed by its name
      Given the value:
        """swift
        let productNames = ["Tea", "Crème brûlée", ""]
        """
      When the StringProtocol laws are checked on the elements of productNames
      Then a suppression can name every law that ran
