/// What the steps of the features about where a law's inputs come from must fail on.
extension LawStepsTests {
    static let failingForInput = failingForInputSetup + failingForInputOutcomes

    static let failingForInputSetup: [Case] = [
        Case(
            testDescription: "a space nobody compiled",
            steps: #"""
                    Given the space:
                      """
                      Every.elements("size", in: ["S", "M", "L"])
                      """

                """#,
            failingStep: #"the space:"#,
            message: #"This code isn't compiled"#
        ),
        Case(
            testDescription: "a second space",
            steps: #"""
                    Given the space:
                      """
                      Every.elements("size", in: ["M", "S", "L"])
                      """
                    And the space:
                      """
                      Every.elements("size", in: ["M", "S", "L"])
                      """

                """#,
            failingStep: #"the space:"#,
            message: #"already has a space"#
        ),
        Case(
            testDescription: "no code",
            steps: #"""
                    When this check runs:
                      """
                      """

                """#,
            failingStep: #"this check runs:"#,
            message: #"There is no code here"#
        ),
        Case(
            testDescription: "a check with another number in it",
            steps: #"""
                    When this check runs:
                      """
                      try await checkEveryCase(
                          of: Every.subsets("basket", of: 10), law: "Basket.fitsTheBox"
                      ) { basket in basket.count < 4 }
                      """

                """#,
            failingStep: #"this check runs:"#,
            message: #"This code isn't compiled"#
        ),
        Case(
            testDescription: "a check with its law changed",
            steps: #"""
                    When this check runs:
                      """
                      try await checkEveryCase(
                          of: Every.subsets("basket", of: 10), law: "Basket.fitsTheBox"
                      ) { basket in true }
                      """

                """#,
            failingStep: #"this check runs:"#,
            message: #"This code isn't compiled"#
        ),
        Case(
            testDescription: "a budget the code shown would not use",
            steps: #"""
                    Given a budget of 5 trials
                    When this check runs:
                      """
                      try await checkEveryCase(
                          of: Every.subsets("basket", of: 10), law: "Basket.fitsTheBox"
                      ) { basket in basket.count < 3 }
                      """

                """#,
            failingStep: #"this check runs:"#,
            message: #"would go unused"#
        ),
        Case(
            testDescription: "strict enforcement the code shown would not use",
            steps: #"""
                    Given strict enforcement
                    When this check runs:
                      """
                      let states = Every.elements("isPaid", in: [false, true])
                      return try await checkStrictWeakOrderingLaws(overEvery: states) { !$0 && $1 }
                      """

                """#,
            failingStep: #"this check runs:"#,
            message: #"would go unused"#
        ),
        Case(
            testDescription: "pairs the code shown would not compare",
            steps: #"""
                    Given every pair of draws compared
                    When this check runs:
                      """
                      try await checkEveryCase(
                          of: Every.subsets("basket", of: 10), law: "Basket.fitsTheBox"
                      ) { basket in basket.count < 3 }
                      """

                """#,
            failingStep: #"this check runs:"#,
            message: #"would go unused"#
        ),
        Case(
            testDescription: "values the code shown would not use",
            steps: #"""
                    Given a value made from every number from 0 to 5
                    When this check runs:
                      """
                      try await checkEveryCase(
                          of: Every.subsets("basket", of: 10), law: "Basket.fitsTheBox"
                      ) { basket in basket.count < 3 }
                      """

                """#,
            failingStep: #"this check runs:"#,
            message: #"would go unused"#
        ),
        Case(
            testDescription: "a type the code shown does not use",
            steps: #"""
                    Given the type:
                      """
                      struct Score: Comparable {
                          let points: Int

                          static func < (left: Self, right: Self) -> Bool {
                              left.points <= right.points
                          }
                      }
                      """
                    When this check runs:
                      """
                      try await checkEveryCase(
                          of: Every.subsets("basket", of: 10), law: "Basket.fitsTheBox"
                      ) { basket in basket.count < 3 }
                      """

                """#,
            failingStep: #"this check runs:"#,
            message: #"The code doesn't use Score"#
        ),
        Case(
            testDescription: "draws compared in two ways",
            steps: #"""
                    Given each draw compared with the 32 before it
                    And every pair of draws compared

                """#,
            failingStep: #"every pair of draws compared"#,
            message: #"already says which draws are compared"#
        ),
        Case(
            testDescription: "draws compared with none",
            steps: #"""
                    Given each draw compared with the 0 before it

                """#,
            failingStep: #"each draw compared with the 0 before it"#,
            message: #"at least the one before it"#
        ),
    ]
}
