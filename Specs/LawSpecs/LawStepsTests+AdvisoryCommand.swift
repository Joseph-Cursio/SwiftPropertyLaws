/// What the steps about the discovery command itself must fail on.
extension LawStepsTests {
    static let failingForCommand: [Case] = [
        Case(
            testDescription: "a flag the command does not take",
            steps: #"""
                    Given the source file:
                      """
                      struct Price { static func == (first: Price, second: Price) -> Bool { true } }
                      """
                    When discovery runs with "--advise"

                """#,
            failingStep: #"discovery runs with "--advise""#,
            message: "unknown argument: --advise"
        ),
        Case(
            testDescription: "a level that is not one",
            steps: #"""
                    Given the source file:
                      """
                      struct Price { static func == (first: Price, second: Price) -> Bool { true } }
                      """
                    When discovery runs with "--advisory --advisory-min most"

                """#,
            failingStep: #"discovery runs with "--advisory --advisory-min most""#,
            message: "invalid value 'most'"
        ),
        Case(
            testDescription: "a flag that does change the generated file",
            steps: #"""
                    Given the source file:
                      """
                      struct Price { static func == (first: Price, second: Price) -> Bool { true } }
                      """
                    When discovery runs with "--extra-import Shop"
                    Then the generated file is the one it writes without "--extra-import Shop"

                """#,
            failingStep: #"the generated file is the one it writes without "--extra-import Shop""#,
            message: "The file differs"
        ),
        Case(
            testDescription: "a comparison with a flag discovery did not get",
            steps: #"""
                    Given the source file:
                      """
                      struct Price { static func == (first: Price, second: Price) -> Bool { true } }
                      """
                    When discovery runs with "--advisory"
                    Then the generated file is the one it writes without "--extra-import Shop"

                """#,
            failingStep: #"the generated file is the one it writes without "--extra-import Shop""#,
            message: "Discovery has not run with that"
        ),
        Case(
            testDescription: "a comparison with no flag",
            steps: #"""
                    Given the source file:
                      """
                      struct Price { static func == (first: Price, second: Price) -> Bool { true } }
                      """
                    When discovery runs with "--advisory"
                    Then the generated file is the one it writes without ""

                """#,
            failingStep: #"the generated file is the one it writes without """#,
            message: "Discovery has not run with that"
        ),
        Case(
            testDescription: "a summary that leaves something out",
            steps: #"""
                    Given the source file:
                      """
                      struct Price: Equatable { let cents: Int }
                      """
                    Then discovery prints this summary:
                      """
                      PropertyLawDiscoveryTool: wrote Tests/DemoTests/PropertyLawTests.generated.swift
                      """

                """#,
            failingStep: "discovery prints this summary:",
            message: "source files scanned: 1"
        ),
        Case(
            testDescription: "a part of a line of the summary",
            steps: #"""
                    Given the source file:
                      """
                      struct Price: Equatable { let cents: Int }
                      """
                    Then the summary has the line "types detected:"

                """#,
            failingStep: #"the summary has the line "types detected:""#,
            message: "types detected: 1"
        ),
        Case(
            testDescription: "a type the summary lists and the table does not",
            steps: #"""
                    Given the source file:
                      """
                      struct Page: Equatable { let image: CGImage }
                      """
                    Then the summary lists these types as needing a `gen()`:
                      | type |

                """#,
            failingStep: "the summary lists these types as needing a `gen()`:",
            message: "the feature has 0 rows, and the result has 1 row"
        ),
        Case(
            testDescription: "no type to write a `gen()` for, when there are too many to name",
            steps: #"""
                    Given the source file:
                      """
                      struct Page0: Equatable { let image: CGImage }
                      struct Page1: Equatable { let image: CGImage }
                      struct Page2: Equatable { let image: CGImage }
                      struct Page3: Equatable { let image: CGImage }
                      struct Page4: Equatable { let image: CGImage }
                      struct Page5: Equatable { let image: CGImage }
                      struct Page6: Equatable { let image: CGImage }
                      struct Page7: Equatable { let image: CGImage }
                      struct Page8: Equatable { let image: CGImage }
                      struct Page9: Equatable { let image: CGImage }
                      struct Page10: Equatable { let image: CGImage }
                      struct Page11: Equatable { let image: CGImage }
                      struct Page12: Equatable { let image: CGImage }
                      struct Page13: Equatable { let image: CGImage }
                      struct Page14: Equatable { let image: CGImage }
                      struct Page15: Equatable { let image: CGImage }
                      struct Page16: Equatable { let image: CGImage }
                      struct Page17: Equatable { let image: CGImage }
                      struct Page18: Equatable { let image: CGImage }
                      struct Page19: Equatable { let image: CGImage }
                      struct Page20: Equatable { let image: CGImage }
                      struct Page21: Equatable { let image: CGImage }
                      struct Page22: Equatable { let image: CGImage }
                      struct Page23: Equatable { let image: CGImage }
                      struct Page24: Equatable { let image: CGImage }
                      struct Page25: Equatable { let image: CGImage }
                      """
                    Then the summary lists these types as needing a `gen()`:
                      | type |

                """#,
            failingStep: "the summary lists these types as needing a `gen()`:",
            message: "The summary counts 26 types, and names 0"
        ),
        Case(
            testDescription: "a type the summary does not list",
            steps: #"""
                    Given the source file:
                      """
                      struct Price: Equatable { let cents: Int }
                      """
                    Then the summary lists these types as needing a `gen()`:
                      | type |
                      | Price |

                """#,
            failingStep: "the summary lists these types as needing a `gen()`:",
            message: "the feature has 1 row, and the result has 0 rows"
        ),
        Case(
            testDescription: "a marker the new file has not got",
            steps: #"""
                    Given the source file:
                      """
                      struct Price: Equatable { let cents: Int }
                      """
                    And a generated file from before, with these lines:
                      """
                      // property-law-suppress: equatable_Cost
                      """
                    Then the generated file still has these suppression markers:
                      | marker |
                      | equatable_Cost |

                """#,
            failingStep: "the generated file still has these suppression markers:",
            message: "the feature has 1 row, and the result has 0 rows"
        ),
        Case(
            testDescription: "a marker the table leaves out",
            steps: #"""
                    Given the source file:
                      """
                      struct Price: Equatable { let cents: Int }
                      """
                    And a generated file from before, with these lines:
                      """
                      // property-law-suppress: equatable_Price
                      """
                    Then the generated file still has these suppression markers:
                      | marker |

                """#,
            failingStep: "the generated file still has these suppression markers:",
            message: "the feature has 0 rows, and the result has 1 row"
        ),
        Case(
            testDescription: "a file nobody wrote",
            steps: #"""
                    Given the source file:
                      """
                      struct Price: Equatable { let cents: Int }
                      """
                    When discovery runs with "--scaffold-out Gen.swift"
                    Then the file "Gen.swift" is:
                      """
                      import PropertyLawKit
                      """

                """#,
            failingStep: #"the file "Gen.swift" is:"#,
            message: "There is no file Gen.swift"
        ),
        Case(
            testDescription: "a file that reads otherwise",
            steps: #"""
                    Given the source file:
                      """
                      struct Price: Equatable { let cents: Int }
                      """
                    When discovery runs with "--advisory"
                    Then the file "Sources/Demo/Demo.swift" is:
                      """
                      struct Price {}
                      """

                """#,
            failingStep: #"the file "Sources/Demo/Demo.swift" is:"#,
            message: "struct Price: Equatable"
        ),
        Case(
            testDescription: "a file from before that discovery replaces",
            steps: #"""
                    Given the source file:
                      """
                      struct Price: Equatable { let cents: Int }
                      """
                    And a generated file from before, with these lines:
                      """
                      // property-law-suppress: equatable_Cost
                      """
                    Then the file "Tests/DemoTests/PropertyLawTests.generated.swift" is:
                      """
                      // property-law-suppress: equatable_Cost
                      """

                """#,
            failingStep: #"the file "Tests/DemoTests/PropertyLawTests.generated.swift" is:"#,
            message: "GENERATED by PropertyLawDiscoveryPlugin"
        ),
        Case(
            testDescription: "no file where there is one",
            steps: #"""
                    Given the source file:
                      """
                      struct Page: Equatable { let image: CGImage }
                      """
                    Then there is no file "Tests/DemoTests/PropertyLawTests.generated.swift"

                """#,
            failingStep: #"there is no file "Tests/DemoTests/PropertyLawTests.generated.swift""#,
            message: "There is one"
        ),
        Case(
            testDescription: "no file before anything has run",
            steps: #"""
                    Then there is no file "Gen.swift"

                """#,
            failingStep: #"there is no file "Gen.swift""#,
            message: "No source file yet"
        ),
        Case(
            testDescription: "another command",
            steps: #"""
                    When the command is "discover --target Demo"

                """#,
            failingStep: #"the command is "discover --target Demo""#,
            message: #"The command starts with "propertylawcheck""#
        ),
        Case(
            testDescription: "another error",
            steps: #"""
                    When the command is "propertylawcheck discover --bogus"
                    Then it stops with the error "unknown argument: --target"

                """#,
            failingStep: #"it stops with the error "unknown argument: --target""#,
            message: "unknown argument: --bogus"
        ),
        Case(
            testDescription: "an error from a command that has none",
            steps: #"""
                    When the command is "propertylawcheck discover --target Demo --advisory"
                    Then it stops with the error "unknown argument: --advisory"

                """#,
            failingStep: #"it stops with the error "unknown argument: --advisory""#,
            message: "It doesn't stop"
        ),
        Case(
            testDescription: "an error before a command",
            steps: #"""
                    Then it stops with the error "missing subcommand"

                """#,
            failingStep: #"it stops with the error "missing subcommand""#,
            message: "No command yet"
        ),
        Case(
            testDescription: "an error only the plugin itself gives",
            steps: #"""
                    When the command is "propertylawcheck discover"
                    Then it stops with the error "missing required flag --target"

                """#,
            failingStep: #"it stops with the error "missing required flag --target""#,
            message: "no test can run that part"
        ),
    ]
}
