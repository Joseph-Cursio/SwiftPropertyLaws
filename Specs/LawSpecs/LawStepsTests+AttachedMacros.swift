extension LawStepsTests {
    /// What the steps about the macros of the kit's own protocols must refuse.
    static let failingAttachedMacros: [Case] = [
        Case(
            testDescription: "a macro of another kind",
            steps: attached("PropertyLawSuite", to: "struct Pad: Equatable {}"),
            failingStep: "@PropertyLawSuite is attached to:",
            message: "They are: @DefensiveCopyTests, @InteractionInvariantTests, @StableIdentityTests, "
        ),
        Case(
            testDescription: "a macro on something that isn't Swift",
            steps: attached("ValueSemanticTests", to: "struct Pad: {"),
            failingStep: "@ValueSemanticTests is attached to:",
            message: "isn't valid Swift"
        ),
        Case(
            testDescription: "a macro on two declarations",
            steps: attached("ValueSemanticTests", to: "struct Pad {}; extension Pad: ValueSemantic {}"),
            failingStep: "@ValueSemanticTests is attached to:",
            message: "attached to one declaration, not 2"
        ),
        Case(
            testDescription: "what a macro writes before there is one",
            steps: """
                    Then the macro writes these law checks:
                      | type | check |

                """,
            failingStep: "the macro writes these law checks:",
            message: "No macro attached yet"
        ),
        Case(
            testDescription: "another test than the macro writes",
            steps: attached("ValueSemanticTests", to: "struct Pad: ValueSemantic {}") + """
                    Then the macro writes this test:
                      \"""
                      struct PadTests {}
                      \"""

                """,
            failingStep: "the macro writes this test:",
            message: "struct PadValueSemanticTests {"
        ),
        Case(
            testDescription: "no test, said to be an empty one",
            steps: attached("ValueSemanticTests", to: "struct Pad {}") + """
                    Then the macro writes this test:
                      \"""
                      \"""

                """,
            failingStep: "the macro writes this test:",
            message: "It also said: @ValueSemanticTests requires"
        ),
        Case(
            testDescription: "a wrong check in what the macro writes",
            steps: attached("ValueSemanticTests", to: "struct Pad: ValueSemantic {}") + """
                    Then the macro writes these law checks:
                      | type | check          |
                      | Pad  | StableIdentity |

                """,
            failingStep: "the macro writes these law checks:",
            message: "+ | Pad  | ValueSemantic"
        ),
        Case(
            testDescription: "no check, where the macro also warned",
            steps: attached("ValueSemanticTests", to: "struct Pad {}") + """
                    Then the macro writes these law checks:
                      | type | check |

                """,
            failingStep: "the macro writes these law checks:",
            message: "It also said: @ValueSemanticTests requires"
        ),
        Case(
            testDescription: "a warning that the macro doesn't give",
            steps: attached("ValueSemanticTests", to: "struct Pad: ValueSemantic {}") + """
                    Then the macro warns "Pad", and writes these law checks:
                      | type | check         |
                      | Pad  | ValueSemantic |

                """,
            failingStep: #"the macro warns "Pad", and writes these law checks:"#,
            message: "It said 0 things"
        ),
        Case(
            testDescription: "other words than the macro's warning",
            steps: attached("DefensiveCopyTests", to: "class Pad: DefensiveCopy {}") + """
                    Then the macro warns "Equatable", and writes these law checks:
                      | type | check         |
                      | Pad  | DefensiveCopy |

                """,
            failingStep: #"the macro warns "Equatable", and writes these law checks:"#,
            message: "It said: Pad is a class that doesn't declare Sendable"
        ),
        Case(
            testDescription: "a wrong check beside a warning",
            steps: attached("DefensiveCopyTests", to: "class Pad: DefensiveCopy {}") + """
                    Then the macro warns "Sendable", and writes these law checks:
                      | type | check |

                """,
            failingStep: #"the macro warns "Sendable", and writes these law checks:"#,
            message: "+ | Pad  | DefensiveCopy"
        ),
        Case(
            testDescription: "no warning in Swift 6 mode, where the macro gives one",
            steps: attached("DefensiveCopyTests", to: "class Pad: DefensiveCopy {}", how: "attached in Swift 6 mode")
                + """
                    Then the macro writes these law checks:
                      | type | check         |
                      | Pad  | DefensiveCopy |

                """,
            failingStep: "the macro writes these law checks:",
            message: "It also said: Pad is a class"
        ),
        Case(
            testDescription: "a mode of Swift that there isn't",
            steps: attached("DefensiveCopyTests", to: "class Pad: DefensiveCopy {}", how: "attached in Swift 3 mode"),
            failingStep: "@DefensiveCopyTests is attached in Swift 3 mode to:",
            message: "it is 5 or 6"
        ),
        Case(
            testDescription: "nothing, where the macro writes a test",
            steps: attached("ValueSemanticTests", to: "struct Pad: ValueSemantic {}") + """
                    Then the macro writes nothing, and says "ValueSemantic"

                """,
            failingStep: #"the macro writes nothing, and says "ValueSemantic""#,
            message: "It wrote:\nstruct PadValueSemanticTests"
        ),
        Case(
            testDescription: "another message than the macro's",
            steps: attached("ValueSemanticTests", to: "struct Pad {}") + """
                    Then the macro writes nothing, and says "DefensiveCopy"

                """,
            failingStep: #"the macro writes nothing, and says "DefensiveCopy""#,
            message: "It said: @ValueSemanticTests requires"
        ),
    ]

    /// The step that attaches a macro to one line of code.
    private static func attached(_ macro: String, to line: String, how: String = "attached") -> String {
        """
                When @\(macro) is \(how) to:
                  \"""
                  \(line)
                  \"""

            """
    }
}
