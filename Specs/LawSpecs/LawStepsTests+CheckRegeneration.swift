/// What the steps of the feature about running discovery again must fail on.
extension LawStepsTests {
    /// Steps about running discovery again.
    static let failingForReruns: [Case] = [
        Case(
            testDescription: "a second first run",
            steps: #"""
                    Given the source file:
                      """
                      struct Money: Hashable { let cents: Int }
                      """
                    And discovery has run
                    And discovery has run

                """#,
            failingStep: "discovery has run",
            message: "Discovery has run already"
        ),
        Case(
            testDescription: "another run before the first",
            steps: #"""
                    Given the source file:
                      """
                      struct Money: Hashable { let cents: Int }
                      """
                    When discovery runs again

                """#,
            failingStep: "discovery runs again",
            message: "Discovery has not run yet"
        ),
        Case(
            testDescription: "a file gained before the first run",
            steps: #"""
                    Given the target gains the source file "More.swift":
                      """
                      struct Price {}
                      """

                """#,
            failingStep: #"the target gains the source file "More.swift":"#,
            message: "Discovery has not run yet"
        ),
        Case(
            testDescription: "an edit before the first run",
            steps: #"""
                    Given the source file:
                      """
                      struct Money: Hashable { let cents: Int }
                      """
                    When the line "// x" is added at the end of the generated file

                """#,
            failingStep: #"the line "// x" is added at the end of the generated file"#,
            message: "Discovery has not run yet"
        ),
        Case(
            testDescription: "an edit above a test that isn't there",
            steps: #"""
                    Given the source file:
                      """
                      struct Money: Hashable { let cents: Int }
                      """
                    And discovery has run
                    When the line "// x" is added above the test codable_Money

                """#,
            failingStep: #"the line "// x" is added above the test codable_Money"#,
            message: "The generated file has no test codable_Money"
        ),
        Case(
            testDescription: "an edit of a line that isn't there",
            steps: #"""
                    Given the source file:
                      """
                      struct Money: Hashable { let cents: Int }
                      """
                    And discovery has run
                    When the line "using: Money.gen()" in the generated file is changed to "using: Money.other()"

                """#,
            failingStep: #"the line "using: Money.gen()" in the generated file is changed to "using: Money.other()""#,
            message: #"has 0 lines "using: Money.gen()", not one"#
        ),
        Case(
            testDescription: "an edit that changes nothing",
            steps: #"""
                    Given the source file:
                      """
                      struct Money: Hashable { let cents: Int }
                      """
                    And discovery has run
                    When the line "for: Money.self," in the generated file is changed to "for: Money.self,"

                """#,
            failingStep: #"the line "for: Money.self," in the generated file is changed to "for: Money.self,""#,
            message: "The step changes nothing"
        ),
        Case(
            testDescription: "a file compared with nothing",
            steps: #"""
                    Given the source file:
                      """
                      struct Money: Hashable { let cents: Int }
                      """
                    And discovery has run
                    Then the generated file is the same as before

                """#,
            failingStep: "the generated file is the same as before",
            message: "Discovery has not run twice"
        ),
        Case(
            testDescription: "a file that is not the same",
            steps: #"""
                    Given the source file:
                      """
                      struct Money: Hashable { let cents: Int }
                      """
                    And discovery has run
                    When the line "// property-law-suppress: hashable_Money" is added at the end of the generated file
                    And discovery runs again
                    And the target gains the source file "More.swift":
                      """
                      struct Price: Hashable { let cents: Int }
                      """
                    And discovery runs again
                    Then the generated file is the same as before

                """#,
            failingStep: "the generated file is the same as before",
            message: "The generated file: not what the feature says"
        ),
        Case(
            testDescription: "the same file with no test in it",
            steps: #"""
                    Given the source file:
                      """
                      struct Money { let cents: Int }
                      """
                    And discovery has run
                    When discovery runs again
                    Then the generated file is the same as before

                """#,
            failingStep: "the generated file is the same as before",
            message: "The generated file has no test"
        ),
    ]

    /// Steps about the text of the generated file.
    static let failingForGeneratedFile: [Case] = [
        Case(
            testDescription: "another generated file",
            steps: #"""
                    Given the source file:
                      """
                      struct Money: Hashable { let cents: Int }
                      """
                    Then the generated file is:
                      """
                      import Testing
                      """

                """#,
            failingStep: "the generated file is:",
            message: "The generated file: not what the feature says"
        ),
        Case(
            testDescription: "lines that aren't together",
            steps: #"""
                    Given the source file:
                      """
                      struct Money: Hashable { let cents: Int }
                      """
                    Then the generated file has these lines together:
                      """
                      import Testing
                      @testable import Demo
                      """

                """#,
            failingStep: "the generated file has these lines together:",
            message: "It doesn't have them"
        ),
        Case(
            testDescription: "part of a line",
            steps: #"""
                    Given the source file:
                      """
                      struct Money: Hashable { let cents: Int }
                      """
                    Then the generated file has these lines together:
                      """
                      import Test
                      """

                """#,
            failingStep: "the generated file has these lines together:",
            message: "It doesn't have them"
        ),
        Case(
            testDescription: "no line",
            steps: #"""
                    Given the source file:
                      """
                      struct Money: Hashable { let cents: Int }
                      """
                    Then the generated file has these lines together:
                      """

                      """

                """#,
            failingStep: "the generated file has these lines together:",
            message: "The step shows no line"
        ),
        Case(
            testDescription: "an import the step leaves out",
            steps: #"""
                    Given the source file:
                      """
                      struct Money: Hashable { let cents: Int }
                      """
                    Then the generated file imports:
                      """
                      import Testing
                      import PropertyLawKit
                      """

                """#,
            failingStep: "the generated file imports:",
            message: "@testable import Demo"
        ),
        Case(
            testDescription: "an import that nobody asked for",
            steps: #"""
                    Given the source file:
                      """
                      struct Money: Hashable { let cents: Int }
                      """
                    Then the generated file imports:
                      """
                      import Testing
                      import PropertyLawKit
                      @testable import Demo
                      import Core
                      """

                """#,
            failingStep: "the generated file imports:",
            message: "The imports: not what the feature says"
        ),
        Case(
            testDescription: "words that an edit put in the file",
            steps: #"""
                    Given the source file:
                      """
                      struct Money: Hashable { let cents: Int }
                      """
                    And discovery has run
                    When the line "// by hand" is added at the end of the generated file
                    Then no line of the generated file has "by hand"

                """#,
            failingStep: #"no line of the generated file has "by hand""#,
            message: "The generated file was edited after the last run"
        ),
        Case(
            testDescription: "words the file has",
            steps: #"""
                    Given the source file:
                      """
                      struct Money: Hashable { let cents: Int }
                      """
                    Then no line of the generated file has "hashable_Money"

                """#,
            failingStep: #"no line of the generated file has "hashable_Money""#,
            message: "It has: "
        ),
        Case(
            testDescription: "no words to look for",
            steps: #"""
                    Given the source file:
                      """
                      struct Money: Hashable { let cents: Int }
                      """
                    Then no line of the generated file has ""

                """#,
            failingStep: #"no line of the generated file has """#,
            message: "The step has nothing to look for"
        ),
    ]
}
