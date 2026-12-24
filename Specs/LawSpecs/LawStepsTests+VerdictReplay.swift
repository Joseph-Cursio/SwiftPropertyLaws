/// What the steps about running a check again, and about smaller counterexamples, must fail on.
extension LawStepsTests {
    static let failingForReplay = failingToReplay + failingToShrink

    private static let stockCount = #"""
            Given the type:
              """
              struct StockCount: Equatable {
                  let units: Int

                  static func == (left: Self, right: Self) -> Bool {
                      left.units == right.units && left.units < 1_000
                  }
              }
              """

        """#

    private static let failingCounts = stockCount + """
            And values made from random numbers from 0 to 2000
            When the Equatable laws are checked

        """

    private static let passingCounts = stockCount + """
            And values made from random numbers from 0 to 500
            When the Equatable laws are checked

        """

    private static let failingToReplay: [Case] = [
        Case(
            testDescription: "a replay of a check that passed",
            steps: passingCounts + "    And the Equatable laws are checked again with the seed the error gives\n",
            failingStep: "the Equatable laws are checked again with the seed the error gives",
            message: "there is no error to take a seed from"
        ),
        Case(
            testDescription: "a replay of a walk, which has no seed",
            steps: stockCount + """
                    And a value made from every number from 998 to 1002
                    When the Equatable laws are checked
                    And the Equatable laws are checked again with the seed the error gives

                """,
            failingStep: "the Equatable laws are checked again with the seed the error gives",
            message: "The error gives no seed to replay with."
        ),
        Case(
            testDescription: "a replay of a check the type has not got",
            steps: failingCounts + """
                    And the Codable laws are checked again with the seed and environment the error gives, on values \
                made from random numbers from 0 to 500

                """,
            failingStep: """
                the Codable laws are checked again with the seed and environment the error gives, on values \
                made from random numbers from 0 to 500
                """,
            message: "The type has no Codable check that takes numbers."
        ),
        Case(
            testDescription: "the same failure, after one check",
            steps: failingCounts + """
                    Then the law "Equatable.reflexivity" fails as it did before, in the same trial

                """,
            failingStep: #"the law "Equatable.reflexivity" fails as it did before, in the same trial"#,
            message: "The laws were only checked once."
        ),
        Case(
            testDescription: "the same failure, where other numbers fail elsewhere",
            steps: failingCounts + """
                    And the Equatable laws are checked again with the seed and environment the error gives, on values \
                made from random numbers from 0 to 1000000
                    Then the law "Equatable.reflexivity" fails as it did before, in the same trial

                """,
            failingStep: #"the law "Equatable.reflexivity" fails as it did before, in the same trial"#,
            message: "How Equatable.reflexivity failed"
        ),
        Case(
            testDescription: "a refusal where the laws ran",
            steps: failingCounts + """
                    Then the check refuses to run, as these differ: "backend"

                """,
            failingStep: #"the check refuses to run, as these differ: "backend""#,
            message: "It didn't refuse. It threw for Equatable.reflexivity."
        ),
        Case(
            testDescription: "a refusal for another reason",
            steps: stockCount + """
                    And values made from random numbers from 0 to 2000
                    And the seed was recorded with another backend
                    When the Equatable laws are checked
                    Then the check refuses to run, as these differ: "swiftVersion"

                """,
            failingStep: #"the check refuses to run, as these differ: "swiftVersion""#,
            message: "actual:   backend"
        ),
    ]

    private static let failingToShrink: [Case] = [
        Case(
            testDescription: "smaller numbers for a check without them",
            steps: stockCount + """
                    And values made from random numbers from 0 to 2000
                    When the Hashable laws are checked, trying smaller numbers after a failure

                """,
            failingStep: "the Hashable laws are checked, trying smaller numbers after a failure",
            message: "There is no check that tries smaller numbers for Hashable of StockCount."
        ),
        Case(
            testDescription: "smaller numbers for a walk",
            steps: stockCount + """
                    And a value made from every number from 998 to 1002
                    When the Equatable laws are checked, trying smaller numbers after a failure

                """,
            failingStep: "the Equatable laws are checked, trying smaller numbers after a failure",
            message: "Trying smaller numbers needs values made from random numbers."
        ),
        Case(
            testDescription: "a first counterexample where there was one",
            steps: failingCounts + """
                    Then the first counterexample to "Equatable.reflexivity" was "x = StockCount(units: 1010)"

                """,
            failingStep: #"the first counterexample to "Equatable.reflexivity" was "x = StockCount(units: 1010)""#,
            message: "has one counterexample, which nothing made smaller"
        ),
        Case(
            testDescription: "the wrong first counterexample",
            steps: stockCount + """
                    And values made from random numbers from 0 to 2000
                    When the Equatable laws are checked, trying smaller numbers after a failure
                    Then the first counterexample to "Equatable.reflexivity" was "x = StockCount(units: 1000)"

                """,
            failingStep: #"the first counterexample to "Equatable.reflexivity" was "x = StockCount(units: 1000)""#,
            message: "x = StockCount(units: 1010); x == x evaluated to false"
        ),
    ]
}
