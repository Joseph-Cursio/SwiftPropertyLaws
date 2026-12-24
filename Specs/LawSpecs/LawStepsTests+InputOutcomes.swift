/// What the steps that read a check's results must fail on.
extension LawStepsTests {
    static let failingForInputOutcomes: [Case] = [
        Case(
            testDescription: "cases before a space",
            steps: #"""
                    Then its cases are, in order:
                      | case   |
                      | size=M |

                """#,
            failingStep: #"its cases are, in order:"#,
            message: #"No space yet"#
        ),
        Case(
            testDescription: "cases in the wrong order",
            steps: #"""
                    Given the space:
                      """
                      Every.elements("size", in: ["M", "S", "L"])
                      """
                    Then its cases are, in order:
                      | case   |
                      | size=S |
                      | size=M |
                      | size=L |

                """#,
            failingStep: #"its cases are, in order:"#,
            message: #"+ | size=M"#
        ),
        Case(
            testDescription: "a case left out",
            steps: #"""
                    Given the space:
                      """
                      Every.elements("size", in: ["M", "S", "L"])
                      """
                    Then its cases are, in order:
                      | case   |
                      | size=M |
                      | size=S |

                """#,
            failingStep: #"its cases are, in order:"#,
            message: #"has 3 rows"#
        ),
        Case(
            testDescription: "cases under another name",
            steps: #"""
                    Given the space:
                      """
                      Every.elements("size", in: ["M", "S", "L"])
                      """
                    Then its cases are, in order:
                      | size |
                      | M    |

                """#,
            failingStep: #"its cases are, in order:"#,
            message: #"The table's columns are case"#
        ),
        Case(
            testDescription: "results before a check",
            steps: #"""
                    Then each law's result is:
                      | law               | result |
                      | Basket.fitsTheBox | passes |

                """#,
            failingStep: #"each law's result is:"#,
            message: #"No laws checked yet"#
        ),
        Case(
            testDescription: "a law that fails, said to pass",
            steps: #"""
                    When this check runs:
                      """
                      try await checkEveryCase(
                          of: Every.subsets("basket", of: 10), law: "Basket.fitsTheBox"
                      ) { basket in basket.count < 3 }
                      """
                    Then each law's result is:
                      | law               | result |
                      | Basket.fitsTheBox | passes |

                """#,
            failingStep: #"each law's result is:"#,
            message: #"+ | Basket.fitsTheBox | fails"#
        ),
        Case(
            testDescription: "a law left out",
            steps: #"""
                    When this check runs:
                      """
                      let states = Every.elements("isPaid", in: [false, true])
                      return try await checkStrictWeakOrderingLaws(overEvery: states) { !$0 && $1 }
                      """
                    Then each law's result is:
                      | law                              | result |
                      | StrictWeakOrdering.irreflexivity | passes |
                      | StrictWeakOrdering.asymmetry     | passes |

                """#,
            failingStep: #"each law's result is:"#,
            message: #"the result has 4 rows"#
        ),
        Case(
            testDescription: "no law listed",
            steps: #"""
                    When this check runs:
                      """
                      try await checkEveryCase(
                          of: Every.subsets("basket", of: 6), law: "Basket.fitsTheBox"
                      ) { basket in basket.count < 7 }
                      """
                    Then each law's result is:
                      | law | result |

                """#,
            failingStep: #"each law's result is:"#,
            message: #"the result has 1 row"#
        ),
        Case(
            testDescription: "the wrong coverage",
            steps: #"""
                    When this check runs:
                      """
                      try await checkEveryCase(
                          of: Every.subsets("basket", of: 6), law: "Basket.fitsTheBox"
                      ) { basket in basket.count < 7 }
                      """
                    Then each law's result is:
                      | law               | covered  |
                      | Basket.fitsTheBox | 63 of 64 |

                """#,
            failingStep: #"each law's result is:"#,
            message: #"64 of 64"#
        ),
        Case(
            testDescription: "the wrong tier for a law",
            steps: #"""
                    When this check runs:
                      """
                      try await checkEveryCase(
                          of: Every.subsets("basket", of: 6), law: "Basket.fitsTheBox"
                      ) { basket in basket.count < 7 }
                      """
                    Then each law's result is:
                      | law               | tier      |
                      | Basket.fitsTheBox | Heuristic |

                """#,
            failingStep: #"each law's result is:"#,
            message: #"Strict"#
        ),
        Case(
            testDescription: "the wrong number of trials",
            steps: #"""
                    When this check runs:
                      """
                      try await checkEveryCase(
                          of: Every.subsets("basket", of: 6), law: "Basket.fitsTheBox"
                      ) { basket in basket.count < 7 }
                      """
                    Then each law's result is:
                      | law               | trials |
                      | Basket.fitsTheBox | 1000   |

                """#,
            failingStep: #"each law's result is:"#,
            message: #"64"#
        ),
        Case(
            testDescription: "a condition where a law has none",
            steps: #"""
                    When this check runs:
                      """
                      try await checkEveryCase(
                          of: Every.subsets("basket", of: 6), law: "Basket.fitsTheBox"
                      ) { basket in basket.count < 7 }
                      """
                    Then each law's result is:
                      | law               | applied |
                      | Basket.fitsTheBox | 0       |

                """#,
            failingStep: #"each law's result is:"#,
            message: #"always"#
        ),
        Case(
            testDescription: "pairs where none were compared",
            steps: #"""
                    When this check runs:
                      """
                      try await checkEveryCase(
                          of: Every.subsets("basket", of: 6), law: "Basket.fitsTheBox"
                      ) { basket in basket.count < 7 }
                      """
                    Then each law's result is:
                      | law               | pairs compared |
                      | Basket.fitsTheBox | 4950           |

                """#,
            failingStep: #"each law's result is:"#,
            message: #"none"#
        ),
        Case(
            testDescription: "a column nobody defined",
            steps: #"""
                    When this check runs:
                      """
                      try await checkEveryCase(
                          of: Every.subsets("basket", of: 6), law: "Basket.fitsTheBox"
                      ) { basket in basket.count < 7 }
                      """
                    Then each law's result is:
                      | law               | seed |
                      | Basket.fitsTheBox | 0    |

                """#,
            failingStep: #"each law's result is:"#,
            message: #"No column is called "seed""#
        ),
        Case(
            testDescription: "results that name no law",
            steps: #"""
                    When this check runs:
                      """
                      try await checkEveryCase(
                          of: Every.subsets("basket", of: 6), law: "Basket.fitsTheBox"
                      ) { basket in basket.count < 7 }
                      """
                    Then each law's result is:
                      | result |
                      | passes |

                """#,
            failingStep: #"each law's result is:"#,
            message: #"The table's first column is law"#
        ),
        Case(
            testDescription: "results of a check that stopped with an error",
            steps: #"""
                    When this check runs:
                      """
                      let customers = Every.elements("customer", in: ["Ana", "Ben", "Cy"])
                      return try await checkEveryCarrier(of: customers) { customer, options in
                          if customer == "Ben" { throw DatabaseIsLocked() }
                          return try await checkEquatablePropertyLaws(using: Gen.always(customer), options: options)
                      }
                      """
                    Then each law's result is:
                      | law |

                """#,
            failingStep: #"each law's result is:"#,
            message: #"The check gave no results"#
        ),
        Case(
            testDescription: "another failure",
            steps: #"""
                    When this check runs:
                      """
                      try await checkEveryCase(
                          of: Every.subsets("basket", of: 10), law: "Basket.fitsTheBox"
                      ) { basket in basket.count < 3 }
                      """
                    Then the failure reads:
                      """
                      ✗ Basket.fitsTheBox  [Strict, failed at case 57 of 1024]
                      """

                """#,
            failingStep: #"the failure reads:"#,
            message: #"basket=[0, 1, 2]"#
        ),
        Case(
            testDescription: "a failure where there is none",
            steps: #"""
                    When this check runs:
                      """
                      try await checkEveryCase(
                          of: Every.subsets("basket", of: 6), law: "Basket.fitsTheBox"
                      ) { basket in basket.count < 7 }
                      """
                    Then the failure reads:
                      """
                      ✓ Basket.fitsTheBox  [Strict, walked all 64 cases]
                      """

                """#,
            failingStep: #"the failure reads:"#,
            message: #"No law failed"#
        ),
        Case(
            testDescription: "a seed where every case was tried",
            steps: #"""
                    When this check runs:
                      """
                      try await checkEveryCase(
                          of: Every.subsets("basket", of: 10), law: "Basket.fitsTheBox"
                      ) { basket in basket.count < 3 }
                      """
                    Then the failure gives the seed to replay it with

                """#,
            failingStep: #"the failure gives the seed to replay it with"#,
            message: #"It doesn't give the seed of Basket.fitsTheBox"#
        ),
        Case(
            testDescription: "a seed where nothing failed",
            steps: #"""
                    When this check runs:
                      """
                      try await checkEveryCase(
                          of: Every.subsets("basket", of: 6), law: "Basket.fitsTheBox"
                      ) { basket in basket.count < 7 }
                      """
                    Then the failure gives the seed to replay it with

                """#,
            failingStep: #"the failure gives the seed to replay it with"#,
            message: #"No law failed"#
        ),
        Case(
            testDescription: "another error",
            steps: #"""
                    When this check runs:
                      """
                      let customers = Every.elements("customer", in: ["Ana", "Ben", "Cy"])
                      return try await checkEveryCarrier(of: customers) { customer, options in
                          if customer == "Ben" { throw DatabaseIsLocked() }
                          return try await checkEquatablePropertyLaws(using: Gen.always(customer), options: options)
                      }
                      """
                    Then the check stops with the error "DatabaseIsLocked()"

                """#,
            failingStep: #"the check stops with the error "DatabaseIsLocked()""#,
            message: #"customer=Ben"#
        ),
        Case(
            testDescription: "an error where a law failed",
            steps: #"""
                    When this check runs:
                      """
                      try await checkEveryCase(
                          of: Every.subsets("basket", of: 10), law: "Basket.fitsTheBox"
                      ) { basket in basket.count < 3 }
                      """
                    Then the check stops with the error "DatabaseIsLocked()"

                """#,
            failingStep: #"the check stops with the error "DatabaseIsLocked()""#,
            message: #"It threw for Basket.fitsTheBox"#
        ),
        Case(
            testDescription: "an error where there is none",
            steps: #"""
                    When this check runs:
                      """
                      try await checkEveryCase(
                          of: Every.subsets("basket", of: 6), law: "Basket.fitsTheBox"
                      ) { basket in basket.count < 7 }
                      """
                    Then the check stops with the error "DatabaseIsLocked()"

                """#,
            failingStep: #"the check stops with the error "DatabaseIsLocked()""#,
            message: #"It threw nothing"#
        ),
    ]
}
