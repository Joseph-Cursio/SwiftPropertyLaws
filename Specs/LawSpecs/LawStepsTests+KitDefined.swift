import SwiftParser
import SwiftSyntax

/// What the steps of the features about the kit's own protocols must fail on.
extension LawStepsTests {
    static let failingForKitDefined = failingSequenceChecks + failingHeldLaws + failingAttachedMacros

    private static let invariantLaw = "InteractionInvariant.invariantHoldsAfterEachStep"

    private static let failingSequenceChecks: [Case] = [
        Case(
            testDescription: "a guard that is not the compiled one",
            steps: """
                    Given the guard:
                      \"""
                      struct OpensWhenClosed: StatefulGuard {
                          func wouldAllow(_ next: Int, given history: [Int]) -> Bool { true }
                      }
                      \"""

                """,
            failingStep: "the guard:",
            message: "isn't OpensWhenClosed as KitFixtures+Invariants.swift has it"
        ),
        Case(
            testDescription: "a second guard",
            steps: shown("OpensWhenClosed", after: "Given the guard:")
                + shown("OpensWhenClosed", after: "And the guard:"),
            failingStep: "the guard:",
            message: "already has a guard"
        ),
        Case(
            testDescription: "a guard the check doesn't use",
            steps: shown("LastSheetWins") + shown("OpensWhenClosed", after: "And the guard:") + """
                    When the InteractionInvariant laws are checked on random sequences of 0 to 4 actions
                    Then the check throws nothing

                """,
            failingStep: "the check throws nothing",
            message: "No check here uses the guard OpensWhenClosed"
        ),
        Case(
            testDescription: "a guard for a check that takes none",
            steps: shown("SketchPad") + shown("OpensWhenClosed", after: "And the guard:") + """
                    When the ValueSemantic laws are checked on random sequences of 1 to 4 changes
                    Then at least one law fails

                """,
            failingStep: "at least one law fails",
            message: "ValueSemantic's check takes no guard"
        ),
        Case(
            testDescription: "a guard on every sequence",
            steps: shown("OneSheetAtATime") + shown("OpensWhenClosed", after: "And the guard:") + """
                    When the InteractionInvariant laws are checked on every sequence of up to 4 actions

                """,
            failingStep: "the InteractionInvariant laws are checked on every sequence of up to 4 actions",
            message: "takes no guard when it tries every sequence"
        ),
        Case(
            testDescription: "sequences for no type",
            steps: """
                    When the ValueSemantic laws are checked on random sequences of 1 to 4 changes

                """,
            failingStep: "the ValueSemantic laws are checked on random sequences of 1 to 4 changes",
            message: "No type yet"
        ),
        Case(
            testDescription: "a sequence check the type has not got",
            steps: shown("SketchPad") + """
                    When the DefensiveCopy laws are checked on random sequences of 1 to 4 changes

                """,
            failingStep: "the DefensiveCopy laws are checked on random sequences of 1 to 4 changes",
            message: "SketchPad has no DefensiveCopy check on sequences here. It has: ValueSemantic."
        ),
        Case(
            testDescription: "every sequence for an async reducer",
            steps: shown("UploadStaysUnderLimit") + """
                    When the InteractionInvariant laws are checked on every sequence of up to 4 actions

                """,
            failingStep: "the InteractionInvariant laws are checked on every sequence of up to 4 actions",
            message: "can't check UploadStaysUnderLimit on every sequence"
        ),
        Case(
            testDescription: "sequences without a change",
            steps: shown("SketchPad") + """
                    When the ValueSemantic laws are checked on random sequences of 0 to 0 changes

                """,
            failingStep: "the ValueSemantic laws are checked on random sequences of 0 to 0 changes",
            message: "without any changes would check nothing"
        ),
        Case(
            testDescription: "random sequences without an action",
            steps: shown("OneSheetAtATime") + """
                    When the InteractionInvariant laws are checked on random sequences of 0 to 0 actions

                """,
            failingStep: "the InteractionInvariant laws are checked on random sequences of 0 to 0 actions",
            message: "without any actions would check nothing"
        ),
        Case(
            testDescription: "every sequence without an action",
            steps: shown("OneSheetAtATime") + """
                    When the InteractionInvariant laws are checked on every sequence of up to 0 actions

                """,
            failingStep: "the InteractionInvariant laws are checked on every sequence of up to 0 actions",
            message: "without any actions would check nothing"
        ),
        Case(
            testDescription: "an invariant with no states to try it on",
            steps: shown("BadgeMatchesInbox") + """
                    When the invariant is checked on any state, reachable or not

                """,
            failingStep: "the invariant is checked on any state, reachable or not",
            message: "Nothing says which numbers"
        ),
        Case(
            testDescription: "a guard for an invariant tried without any action",
            steps: shown("BadgeMatchesInbox") + shown("OpensWhenClosed", after: "And the guard:") + """
                    And values made from random numbers from 0 to 5
                    When the invariant is checked on any state, reachable or not

                """,
            failingStep: "the invariant is checked on any state, reachable or not",
            message: "takes no guard when it runs no actions"
        ),
        Case(
            testDescription: "numbers for a check that draws none",
            steps: shown("SketchPad") + """
                    And values made from random numbers from 0 to 5
                    When the ValueSemantic laws are checked on random sequences of 1 to 4 changes

                """,
            failingStep: "the ValueSemantic laws are checked on random sequences of 1 to 4 changes",
            message: "so the numbers would go unused"
        ),
        Case(
            testDescription: "an invariant tried on every state",
            steps: shown("BadgeMatchesInbox") + """
                    And a value made from every number from 0 to 5
                    When the invariant is checked on any state, reachable or not
                    Then the check throws nothing

                """,
            failingStep: "the check throws nothing",
            message: "on random states only"
        ),
    ]

    private static let failingHeldLaws: [Case] = [
        Case(
            testDescription: "the wrong number of cases",
            steps: shown("LastSheetWins") + """
                    When the InteractionInvariant laws are checked on every sequence of up to 4 actions
                    Then every law holds in every case there is:
                      | law             | cases |
                      | \(invariantLaw) | 81    |

                """,
            failingStep: "every law holds in every case there is:",
            message: "| 121"
        ),
        Case(
            testDescription: "a law left out of the cases",
            steps: shown("ClockHour") + """
                    And a value made from every number from 0 to 11
                    When the Group laws are checked without the inherited ones
                    Then every law holds in every case there is:
                      | law                      | cases |
                      | Group.combineLeftInverse | 12    |

                """,
            failingStep: "every law holds in every case there is:",
            message: "+ | Group.combineRightInverse | 12"
        ),
        Case(
            testDescription: "every case, where values were random",
            steps: shown("ClockHour") + """
                    And values made from random numbers from 0 to 11
                    When the Semigroup laws are checked
                    Then every law holds in every case there is:
                      | law                            | cases |
                      | Semigroup.combineAssociativity | 1728  |

                """,
            failingStep: "every law holds in every case there is:",
            message: "was checked on random values, not on every case"
        ),
        Case(
            testDescription: "nothing to leave out of a check that inherits nothing",
            steps: shown("CheckDigit") + """
                    And a value made from every number from 0 to 10
                    When the Ring laws are checked without the inherited ones
                    Then the check throws nothing

                """,
            failingStep: "the check throws nothing",
            message: "Ring inherits no laws"
        ),
        Case(
            testDescription: "a law that is only warned about, said to hold",
            steps: shown("BadgeMatchesInbox") + """
                    And values made from random numbers from 0 to 5
                    When the invariant is checked on any state, reachable or not
                    Then every law holds:
                      | law                                |
                      | InteractionInvariant.isFalsifiable |

                """,
            failingStep: "every law holds:",
            message: "InteractionInvariant.isFalsifiable didn't hold"
        ),
        Case(
            testDescription: "a law that broke, said to hold",
            steps: shown("SketchPad") + """
                    When the ValueSemantic laws are checked on random sequences of 1 to 4 changes
                    Then every law holds:
                      | law                                   |
                      | ValueSemantic.copyMutationDoesNotLeak |

                """,
            failingStep: "every law holds:",
            message: "The check threw for ValueSemantic.copyMutationDoesNotLeak"
        ),
        Case(
            testDescription: "a law left out of those that hold",
            steps: shown("PlayQueue") + """
                    When the ValueSemantic laws are checked on random sequences of 1 to 4 changes
                    Then every law holds:
                      | law                                   |
                      | ValueSemantic.copyMutationDoesNotLeak |

                """,
            failingStep: "every law holds:",
            message: "+ | ValueSemantic.copyMutationDoesNotLeakUnderInterleaving"
        ),
        Case(
            testDescription: "a failing law, where all hold",
            steps: shown("PlayQueue") + """
                    When the ValueSemantic laws are checked on random sequences of 1 to 4 changes
                    Then at least one law fails

                """,
            failingStep: "at least one law fails",
            message: "No law failed. It checked ValueSemantic.copyMutationDoesNotLeak, "
        ),
    ]

    private static let failingAttachedMacros: [Case] = [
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
    private static func attached(_ macro: String, to line: String) -> String {
        """
                When @\(macro) is attached to:
                  \"""
                  \(line)
                  \"""

            """
    }

    /// The step that shows a compiled type, with its code read from its own file. Empty if it isn't there, so that the
    /// case fails at another step than it says.
    private static func shown(_ typeName: String, after step: String = "Given the type:") -> String {
        guard let fixture = try? KitFixtures.named(typeName),
              let source = try? String(contentsOfFile: fixture.file, encoding: .utf8),
              let declaration = Parser.parse(source: source).statements.first(where: { statement in
                  (try? KitFixture.typeName(in: statement.trimmedDescription)) == typeName
              }) else {
            return ""
        }
        let code = declaration.trimmedDescription.split(separator: "\n").map { "      \($0)" }
        let lines = ["    \(step)", "      \"\"\""] + code + ["      \"\"\""]
        return lines.joined(separator: "\n") + "\n"
    }
}
