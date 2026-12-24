/// What the steps of the features about failures, suppressions and replay must fail on.
extension LawStepsTests {
    static let failingForVerdict = failingForResults + failingForWarnings + failingForReplay + failingForStandardTypes

    private static let price = #"""
            Given the type:
              """
              struct Price: Hashable {
                  let cents: Int

                  static func == (left: Self, right: Self) -> Bool {
                      left.cents / 100 == right.cents / 100
                  }
              }
              """

        """#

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

    private static let packingItem = #"""
            Given the type:
              """
              struct PackingItem: Identifiable {
                  let number: Int

                  var id: UUID { UUID() }
              }
              """
            And values made from random numbers from 1 to 50

        """#

    /// The Equatable laws pass on these prices.
    private static let passingPrices = price + """
            And a value made from every number from 0 to 5
            When the Equatable laws are checked

        """

    /// The laws of Equatable but reflexivity pass on these counts, which are drawn.
    private static let failingCounts = stockCount + """
            And values made from random numbers from 0 to 2000
            When the Equatable laws are checked

        """

    private static func failing(_ setup: String, _ step: String, because message: String, table: String = "") -> Case {
        Case(
            testDescription: "\(step) [\(message)]",
            steps: setup + "    Then \(step)\n" + table,
            failingStep: step,
            message: message
        )
    }

    private static func table(_ rows: String...) -> String {
        rows.map { "      | \($0) |\n" }.joined()
    }

    private static let failingForResults: [Case] = [
        failing(
            price, #"the law "reflexivity" is skipped because "it is""#, because: "A law is named as in"
        ),
        failing(
            price, #"the law "Equatable." is an intentional violation because "it is""#, because: "A law is named as in"
        ),
        failing(
            passingPrices,
            "the check returns these results:",
            because: "+ | Equatable.negationConsistency",
            table: table(
                "law | result", "Equatable.reflexivity | passed", "Equatable.symmetry | passed",
                "Equatable.transitivity | passed"
            )
        ),
        failing(
            passingPrices,
            "the check returns these results:",
            because: "- | Equatable.reflexivity",
            table: table(
                "law | result", "Equatable.reflexivity | skipped: no", "Equatable.symmetry | passed",
                "Equatable.transitivity | passed", "Equatable.negationConsistency | passed"
            )
        ),
        failing(
            failingCounts,
            "the check returns these results:",
            because: "The check threw for Equatable.reflexivity, so it returned no results.",
            table: table("law | result", "Equatable.reflexivity | failed")
        ),
        failing(passingPrices, #"the law "Equatable.symmetry" ran 0 trials"#, because: "actual:   36"),
        failing(passingPrices, #"the law "Hashable.distribution" ran 0 trials"#, because: "There are 0 results for"),
        failing(
            passingPrices, #"the condition of "Equatable.symmetry" held in 0 of 36 trials"#, because: "has no condition"
        ),
        failing(
            passingPrices, #"the condition of "Equatable.transitivity" held in 0 of 216 trials"#, because: "216 of 216"
        ),
        failing(
            failingCounts,
            #"the report on "Equatable.reflexivity" reads:"#,
            because: "Counterexample: x = StockCount(units: 1010)",
            table: "      \"\"\"\n      ✗ Equatable.reflexivity  [Strict, 3 trials]\n      \"\"\"\n"
        ),
        failing(
            passingPrices,
            #"the report on "Equatable.reflexivity" doesn't mention "x""#,
            because: "The check threw no error about Equatable.reflexivity. It threw nothing."
        ),
        failing(
            failingCounts,
            #"the report on "Equatable.reflexivity" doesn't mention "Replay with seed""#,
            because: "mentions \"Replay with seed\""
        ),
    ]

    private static let failingForWarnings: [Case] = [
        failing(
            packingItem + "    When the Identifiable laws are checked\n",
            "the check only warns about these laws:",
            because: "+ | Identifiable.idStability | Conventional",
            table: table("law | tier", "Identifiable.idStability | Heuristic")
        ),
        failing(
            packingItem + "    When the Identifiable laws are checked\n",
            "the check only warns about these laws:",
            because: "The table names no law",
            table: table("law | tier")
        ),
        failing(
            packingItem + "    And strict enforcement\n    When the Identifiable laws are checked\n",
            "the check only warns about these laws:",
            because: "It also threw for Identifiable.idStability",
            table: table("law | tier", "Identifiable.idStability | Conventional")
        ),
        failing(
            packingItem + "    When the Identifiable laws are checked\n",
            "the check also warns about these laws:",
            because: "It threw for no law",
            table: table("law | tier", "Identifiable.idStability | Conventional")
        ),
        failing(
            failingCounts,
            "the check also warns about these laws:",
            because: "The laws it warned about",
            table: table("law | tier", "Hashable.distribution | Heuristic")
        ),
    ]

    private static let failingForStandardTypes: [Case] = [
        failing(
            "",
            "the Hashable laws are checked on the standard type [Int]",
            because: "There is no check called Hashable of [Int]"
        ),
        failing(price, "the Hashable laws are checked on the standard type Int", because: "The scenario shows a type"),
        failing(
            "    Given a budget of 10 trials\n    When the Hashable laws are checked on the standard type Int\n",
            #"the laws checked are "3 Hashable""#,
            because: "4 Equatable, 3 Hashable"
        ),
        failing(
            """
                Given a budget of 10 trials
                When the Hashable laws are checked on the standard type Int without the inherited ones

            """,
            #"the laws checked are "4 Equatable, 3 Hashable""#,
            because: "actual:   3 Hashable"
        ),
        failing(
            "",
            "the Hashable laws are checked on the standard type [Int] without the inherited ones",
            because: "There is no check called Hashable of [Int]"
        ),
    ]
}
