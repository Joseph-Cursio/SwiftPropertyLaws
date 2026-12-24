/// What the steps about a type with no generator must fail on.
extension LawStepsTests {
    static let failingForNotMade: [Case] = [
        Case(
            testDescription: "a type that can be made",
            steps: #"""
                    Given the source file:
                      """
                      struct Money: Equatable { let cents: Int }
                      """
                    Then neither discovery nor the macro can make Money

                """#,
            failingStep: #"neither discovery nor the macro can make Money"#,
            message: "Discovery makes Money from Gen<Int>.int().map { Money(cents: $0) }"
        ),
        Case(
            testDescription: "a type only discovery can make",
            steps: #"""
                    Given the source file:
                      """
                      struct Customer: Equatable { let id: Int }
                      struct Order: Equatable { let customer: Customer }
                      """
                    Then neither discovery nor the macro can make Order

                """#,
            failingStep: #"neither discovery nor the macro can make Order"#,
            message: "Discovery makes Order from"
        ),
        Case(
            testDescription: "a type only the macro can make",
            steps: #"""
                    Given the source file:
                      """
                      struct Account: Equatable { fileprivate let pin: Int }
                      """
                    Then neither discovery nor the macro can make Account

                """#,
            failingStep: #"neither discovery nor the macro can make Account"#,
            message: "The macro makes Account from"
        ),
        Case(
            testDescription: "a type discovery can make",
            steps: #"""
                    Given the source file:
                      """
                      struct Money: Equatable { let cents: Int }
                      """
                    Then discovery can't make Money

                """#,
            failingStep: #"discovery can't make Money"#,
            message: "Discovery makes Money from"
        ),
        Case(
            testDescription: "a type the macro can make",
            steps: #"""
                    Given the source file:
                      """
                      struct Money: Equatable { let cents: Int }
                      """
                    Then the macro can't make Money

                """#,
            failingStep: #"the macro can't make Money"#,
            message: "The macro makes Money from"
        ),
        Case(
            testDescription: "your own generator taken for a missing one",
            steps: #"""
                    Given the source file:
                      """
                      struct Money: Equatable { let cents: Int; static func gen() -> Int { 0 } }
                      """
                    Then neither discovery nor the macro can make Money

                """#,
            failingStep: #"neither discovery nor the macro can make Money"#,
            message: "Discovery makes Money from Money.gen()"
        ),
        Case(
            testDescription: "a warning about another property",
            steps: #"""
                    Given the source file:
                      """
                      struct Theme: Equatable { let accent: NSColor }
                      """
                    Then the macro's warning about Theme says "stored property `background: NSColor`"

                """#,
            failingStep: #"the macro's warning about Theme says "stored property `background: NSColor`""#,
            message: "The macro warns: Cannot derive a generator for `Theme`"
        ),
        Case(
            testDescription: "a warning that says nothing",
            steps: #"""
                    Given the source file:
                      """
                      struct Theme: Equatable { let accent: NSColor }
                      """
                    Then the macro's warning about Theme says ""

                """#,
            failingStep: #"the macro's warning about Theme says """#,
            message: "The macro warns: Cannot derive a generator for `Theme`"
        ),
        Case(
            testDescription: "a warning where there is none",
            steps: #"""
                    Given the source file:
                      """
                      struct Money: Equatable { let cents: Int }
                      """
                    Then the macro's warning about Money says "Int"

                """#,
            failingStep: #"the macro's warning about Money says "Int""#,
            message: "The macro warns of nothing about Money"
        ),
        Case(
            testDescription: "another reason in the summary",
            steps: #"""
                    Given the source file:
                      """
                      struct Theme: Equatable { let accent: NSColor }
                      """
                    Then discovery's summary says:
                      """
                      types needing manual gen() (1):
                      [1] user-defined init
                      """

                """#,
            failingStep: #"discovery's summary says:"#,
            message: "[1] unsupported member type (nested/custom)"
        ),
        Case(
            testDescription: "summary lines that are not next to each other",
            steps: #"""
                    Given the source file:
                      """
                      struct Theme: Equatable { let accent: NSColor }
                      """
                    Then discovery's summary says:
                      """
                      types needing manual gen() (1):
                      - Theme
                      """

                """#,
            failingStep: #"discovery's summary says:"#,
            message: "The summary is:"
        ),
        Case(
            testDescription: "an empty summary",
            steps: #"""
                    Given the source file:
                      """
                      struct Theme: Equatable { let accent: NSColor }
                      """
                    Then discovery's summary says:
                      """
                      """

                """#,
            failingStep: #"discovery's summary says:"#,
            message: "The summary is:"
        ),
    ]
}
