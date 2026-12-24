/// What the steps the discovery features share must fail on.
extension LawStepsTests {
    static let failingForDiscovery: [Case] = [
        Case(
            testDescription: "a source file that isn't Swift",
            steps: #"""
                    Given the source file:
                      """
                      struct Money: {
                      """

                """#,
            failingStep: "the source file:",
            message: "isn't valid Swift"
        ),
        Case(
            testDescription: "a second source file of one name",
            steps: #"""
                    Given the source file "Money.swift":
                      """
                      struct Money {}
                      """
                    And the source file "Money.swift":
                      """
                      struct Price {}
                      """

                """#,
            failingStep: #"the source file "Money.swift":"#,
            message: "already has a file Money.swift"
        ),
        Case(
            testDescription: "discovery with nothing to read",
            steps: """
                    Then discovery writes no check

                """,
            failingStep: "discovery writes no check",
            message: "No source file yet"
        ),
        Case(
            testDescription: "no check where there is no type at all",
            steps: #"""
                    Given the source file:
                      """
                      func total() -> Int { 0 }
                      """
                    Then discovery writes no check

                """#,
            failingStep: "discovery writes no check",
            message: "Discovery found no type at all"
        ),
        Case(
            testDescription: "a wrong check",
            steps: #"""
                    Given the source file:
                      """
                      struct Money: Hashable { let cents: Int }
                      """
                    Then discovery writes these checks:
                      | type  | checks    |
                      | Money | Equatable |

                """#,
            failingStep: "discovery writes these checks:",
            message: "+ | Money | Hashable"
        ),
        Case(
            testDescription: "no check where there is one",
            steps: #"""
                    Given the source file:
                      """
                      struct Money: Hashable { let cents: Int }
                      """
                    Then discovery writes no check

                """#,
            failingStep: "discovery writes no check",
            message: "It writes Money: Hashable"
        ),
        Case(
            testDescription: "a table with other columns",
            steps: #"""
                    Given the source file:
                      """
                      struct Money: Hashable { let cents: Int }
                      """
                    Then discovery writes these checks:
                      | checks   | type  |
                      | Hashable | Money |

                """#,
            failingStep: "discovery writes these checks:",
            message: "The table's columns are type and checks"
        ),
    ]
}
