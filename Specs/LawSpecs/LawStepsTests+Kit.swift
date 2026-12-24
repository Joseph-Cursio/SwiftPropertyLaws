/// What the steps every feature about law checks shares must fail on.
extension LawStepsTests {
    static let failingForKit: [Case] = [
        Case(
            testDescription: "code that is not the compiled type",
            steps: #"""
                    Given the type:
                      """
                      struct Price: Hashable {
                          let cents: Int

                          static func == (left: Self, right: Self) -> Bool {
                              left.cents / 10 == right.cents / 100
                          }
                      }
                      """

                """#,
            failingStep: #"the type:"#,
            message: "isn't Price as KitFixtures+Verdict.swift has it"
        ),
        Case(
            testDescription: "a type nobody compiled",
            steps: #"""
                    Given the type:
                      """
                      struct Prize: Hashable {
                          let cents: Int

                          static func == (left: Prize, right: Prize) -> Bool {
                              left.cents / 100 == right.cents / 100
                          }
                      }
                      """

                """#,
            failingStep: #"the type:"#,
            message: "No fixture is called Prize"
        ),
        Case(
            testDescription: "a check the type has not got",
            steps: #"""
                    Given the type:
                      """
                      struct Price: Hashable {
                          let cents: Int

                          static func == (left: Self, right: Self) -> Bool {
                              left.cents / 100 == right.cents / 100
                          }
                      }
                      """
                    And a value made from every number from 0 to 5
                    When the Codable laws are checked

                """#,
            failingStep: #"the Codable laws are checked"#,
            message: "Price has no Codable check here. It has: Equatable, Hashable."
        ),
        Case(
            testDescription: "no numbers to make values from",
            steps: #"""
                    Given the type:
                      """
                      struct Price: Hashable {
                          let cents: Int

                          static func == (left: Self, right: Self) -> Bool {
                              left.cents / 100 == right.cents / 100
                          }
                      }
                      """
                    When the Hashable laws are checked

                """#,
            failingStep: #"the Hashable laws are checked"#,
            message: "Nothing says which numbers"
        ),
        Case(
            testDescription: "no throw where there is one",
            steps: #"""
                    Given the type:
                      """
                      struct Price: Hashable {
                          let cents: Int

                          static func == (left: Self, right: Self) -> Bool {
                              left.cents / 100 == right.cents / 100
                          }
                      }
                      """
                    And a value made from every number from 0 to 5
                    When the Hashable laws are checked
                    Then the check throws nothing

                """#,
            failingStep: #"the check throws nothing"#,
            message: "It threw for Hashable.equalityConsistency"
        ),
        Case(
            testDescription: "the wrong tier",
            steps: #"""
                    Given the type:
                      """
                      struct Price: Hashable {
                          let cents: Int

                          static func == (left: Self, right: Self) -> Bool {
                              left.cents / 100 == right.cents / 100
                          }
                      }
                      """
                    And a value made from every number from 0 to 5
                    When the Hashable laws are checked
                    Then the check throws, naming these laws:
                      | law                          | tier         |
                      | Hashable.equalityConsistency | Conventional |

                """#,
            failingStep: #"the check throws, naming these laws:"#,
            message: "Hashable.equalityConsistency"
        ),
        Case(
            testDescription: "the wrong counterexample",
            steps: #"""
                    Given the type:
                      """
                      struct Price: Hashable {
                          let cents: Int

                          static func == (left: Self, right: Self) -> Bool {
                              left.cents / 100 == right.cents / 100
                          }
                      }
                      """
                    And a value made from every number from 0 to 5
                    When the Hashable laws are checked
                    Then the counterexample to "Hashable.equalityConsistency" mentions "cents: 5"

                """#,
            failingStep: #"the counterexample to "Hashable.equalityConsistency" mentions "cents: 5""#,
            message: "x = Price(cents: 0), y = Price(cents: 1)"
        ),
        Case(
            testDescription: "a law that was not checked",
            steps: #"""
                    Given the type:
                      """
                      struct Price: Hashable {
                          let cents: Int

                          static func == (left: Self, right: Self) -> Bool {
                              left.cents / 100 == right.cents / 100
                          }
                      }
                      """
                    And a value made from every number from 0 to 5
                    When the Hashable laws are checked
                    Then the counterexample to "Codable.roundTrip" is "x"

                """#,
            failingStep: #"the counterexample to "Codable.roundTrip" is "x""#,
            message: "There is no result for Codable.roundTrip"
        ),
        Case(
            testDescription: "a throw for laws the table doesn't name",
            steps: #"""
                    Given the type:
                      """
                      struct Price: Hashable {
                          let cents: Int

                          static func == (left: Self, right: Self) -> Bool {
                              left.cents / 100 == right.cents / 100
                          }
                      }
                      """
                    And a value made from every number from 0 to 5
                    When the Equatable laws are checked
                    Then the check throws, naming these laws:
                      | law | tier |

                """#,
            failingStep: "the check throws, naming these laws:",
            message: "The table names no law"
        ),
        Case(
            testDescription: "no warning from a check that refused to run",
            steps: #"""
                    Given the type:
                      """
                      struct Price: Hashable {
                          let cents: Int

                          static func == (left: Self, right: Self) -> Bool {
                              left.cents / 100 == right.cents / 100
                          }
                      }
                      """
                    And values made from random numbers from 0 to 5
                    And the seed was recorded with another backend
                    When the Equatable laws are checked
                    Then no law is warned about

                """#,
            failingStep: "no law is warned about",
            message: "It checked no law"
        ),
        Case(
            testDescription: "an outcome before a check",
            steps: #"""
                    Then the check throws nothing

                """#,
            failingStep: #"the check throws nothing"#,
            message: "No laws checked yet"
        ),
    ]
}
