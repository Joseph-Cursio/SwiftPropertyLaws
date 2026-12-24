/// What the steps of the features about which checks a type gets must fail on.
extension LawStepsTests {
    static let failingForCheck = failingForDeclarations + failingForSkippedTypes + failingForReruns
        + failingForGeneratedFile

    /// Steps about the macro and discovery on one declaration.
    private static let failingForDeclarations: [Case] = [
        Case(
            testDescription: "a protocol the kit doesn't know",
            steps: #"""
                    Given a type that declares "Equatable, Hashble"

                """#,
            failingStep: #"a type that declares "Equatable, Hashble""#,
            message: "The kit has no laws for Hashble"
        ),
        Case(
            testDescription: "a second type for the macro",
            steps: #"""
                    Given the type declared as:
                      """
                      struct Money: Hashable { let cents: Int }
                      """
                    And a type that declares "Hashable"

                """#,
            failingStep: #"a type that declares "Hashable""#,
            message: "already has a file"
        ),
        Case(
            testDescription: "a type with something beside it",
            steps: #"""
                    Given the type declared as:
                      """
                      struct Money: Hashable { let cents: Int }
                      extension Money: Codable {}
                      """

                """#,
            failingStep: "the type declared as:",
            message: "must declare one type, and nothing beside it"
        ),
        Case(
            testDescription: "code for the macro that isn't a type",
            steps: #"""
                    Given the type declared as:
                      """
                      let cents = 5
                      """

                """#,
            failingStep: "the type declared as:",
            message: "must declare one type, and nothing beside it"
        ),
        Case(
            testDescription: "both checks before there is a type",
            steps: #"""
                    Given the source file:
                      """
                      struct Money: Hashable { let cents: Int }
                      """
                    Then the macro and discovery both write the checks "Hashable"

                """#,
            failingStep: #"the macro and discovery both write the checks "Hashable""#,
            message: "No type yet"
        ),
        Case(
            testDescription: "a check neither writes",
            steps: #"""
                    Given the type declared as:
                      """
                      struct Money: Hashable { let cents: Int }
                      """
                    Then the macro and discovery both write the checks "Equatable, Hashable"

                """#,
            failingStep: #"the macro and discovery both write the checks "Equatable, Hashable""#,
            message: "The macro writes Hashable. Discovery writes Hashable."
        ),
        Case(
            testDescription: "the checks in another order",
            steps: #"""
                    Given a type that declares "Codable, Hashable"
                    Then the macro and discovery both write the checks "Codable, Hashable"

                """#,
            failingStep: #"the macro and discovery both write the checks "Codable, Hashable""#,
            message: "The macro writes Hashable, Codable."
        ),
        Case(
            testDescription: "no check where both write one",
            steps: #"""
                    Given the type declared as:
                      """
                      struct Money: Hashable { let cents: Int }
                      """
                    Then the macro and discovery both write the checks "none"

                """#,
            failingStep: #"the macro and discovery both write the checks "none""#,
            message: "The macro writes Hashable."
        ),
        Case(
            testDescription: "a check that only the macro leaves out",
            steps: #"""
                    Given the type declared as:
                      """
                      struct Money: Hashable { let cents: Int }
                      """
                    And the source file "More.swift":
                      """
                      extension Money: Codable {}
                      """
                    Then the macro and discovery both write the checks "Hashable, Codable"

                """#,
            failingStep: #"the macro and discovery both write the checks "Hashable, Codable""#,
            message: "The macro writes Hashable. Discovery writes Hashable, Codable."
        ),
        Case(
            testDescription: "a check that only discovery adds",
            steps: #"""
                    Given the type declared as:
                      """
                      struct Money: Hashable { let cents: Int }
                      """
                    And the source file "More.swift":
                      """
                      extension Money: Codable {}
                      """
                    Then the macro and discovery both write the checks "Hashable"

                """#,
            failingStep: #"the macro and discovery both write the checks "Hashable""#,
            message: "The macro writes Hashable. Discovery writes Hashable, Codable."
        ),
        Case(
            testDescription: "a warning where the macro writes a check",
            steps: #"""
                    Given the type declared as:
                      """
                      struct Money: Hashable { let cents: Int }
                      """
                    Then the macro writes no check, and warns "Type has no"

                """#,
            failingStep: #"the macro writes no check, and warns "Type has no""#,
            message: "The macro writes Hashable."
        ),
        Case(
            testDescription: "a warning the macro doesn't give",
            steps: #"""
                    Given a type that declares "CaseIterable"
                    Then the macro writes no check, and warns "No cases"

                """#,
            failingStep: #"the macro writes no check, and warns "No cases""#,
            message: "The macro warns: Type has no recognized"
        ),
        Case(
            testDescription: "a warning of no words",
            steps: #"""
                    Given a type that declares "CaseIterable"
                    Then the macro writes no check, and warns ""

                """#,
            failingStep: #"the macro writes no check, and warns """#,
            message: "The macro warns: Type has no recognized"
        ),
    ]

    /// Steps about skipped types.
    private static let failingForSkippedTypes: [Case] = [
        Case(
            testDescription: "a skipped type the table leaves out",
            steps: #"""
                    Given the source file:
                      """
                      private struct Money: Hashable { let cents: Int }
                      struct Price: Hashable { let cents: Int }
                      """
                    Then discovery skips these types:
                      | type | reason |

                """#,
            failingStep: "discovery skips these types:",
            message: "+ | Money | declared `private`"
        ),
        Case(
            testDescription: "a wrong reason",
            steps: #"""
                    Given the source file:
                      """
                      private struct Money: Hashable { let cents: Int }
                      struct Price: Hashable { let cents: Int }
                      """
                    Then discovery skips these types:
                      | type  | reason |
                      | Money | declared `fileprivate` — not nameable from another file |

                """#,
            failingStep: "discovery skips these types:",
            message: "+ | Money | declared `private`"
        ),
        Case(
            testDescription: "a skipped type that has a suite",
            steps: #"""
                    Given the source file:
                      """
                      private struct Money: Hashable { let cents: Int }
                      struct Price: Hashable { let cents: Int }
                      """
                    Then discovery skips these types:
                      | type  | reason |
                      | Money | declared `private` — not nameable from another file |
                      | Price | declared `private` — not nameable from another file |

                """#,
            failingStep: "discovery skips these types:",
            message: "- | Price | declared `private`"
        ),
        Case(
            testDescription: "skipped types under other columns",
            steps: #"""
                    Given the source file:
                      """
                      private struct Money: Hashable { let cents: Int }
                      struct Price: Hashable { let cents: Int }
                      """
                    Then discovery skips these types:
                      | type  | why |
                      | Money | declared `private` — not nameable from another file |

                """#,
            failingStep: "discovery skips these types:",
            message: "The table's columns are type and reason"
        ),
        Case(
            testDescription: "no skipped type where there is one",
            steps: #"""
                    Given the source file:
                      """
                      private struct Money: Hashable { let cents: Int }
                      struct Price: Hashable { let cents: Int }
                      """
                    Then discovery skips no type

                """#,
            failingStep: "discovery skips no type",
            message: "It skips Money: declared `private`"
        ),
        Case(
            testDescription: "no skipped type where there is no type at all",
            steps: #"""
                    Given the source file:
                      """
                      func total() -> Int { 5 }
                      """
                    Then discovery skips no type

                """#,
            failingStep: "discovery skips no type",
            message: "Discovery found no type at all"
        ),
        Case(
            testDescription: "a skipped type the file still names",
            steps: #"""
                    Given the source file:
                      """
                      private struct Money: Hashable { let cents: Int }
                      struct Price: Hashable { let cents: Int }
                      """
                    Then the generated file names only the types "Price"

                """#,
            failingStep: #"the generated file names only the types "Price""#,
            message: "It names Price, Money."
        ),
        Case(
            testDescription: "a type the file doesn't name",
            steps: #"""
                    Given the source file:
                      """
                      struct Money: Hashable { let cents: Int }
                      """
                    Then the generated file names only the types "Money, Price"

                """#,
            failingStep: #"the generated file names only the types "Money, Price""#,
            message: "It names Money."
        ),
    ]
}
