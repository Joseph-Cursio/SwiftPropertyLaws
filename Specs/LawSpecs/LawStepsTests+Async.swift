/// What the steps of the features about async laws must fail on.
extension LawStepsTests {
    static let failingForAsync: [Case] = failingAsyncSetup + failingAsyncOutcomes + failingAsyncRuns

    /// An operator that passes every law.
    private static let firstOnly = #"""
            Given the operator:
              """
              func firstOnly(_ source: LifetimeProbeSource<Int>) -> some AsyncSequence & Sendable {
                  source.prefix(1)
              }
              """

        """#

    /// An operator that fails finishedStaysFinished, and only that.
    private static let pausing = #"""
            Given the operator:
              """
              func slowed(_ source: LifetimeProbeSource<Int>, _ clock: LawClock) -> some AsyncSequence & Sendable {
                  source.map { element in
                      try await clock.sleep(for: .seconds(1))
                      return element
                  }
              }
              """
            And a source that yields "1"

        """#

    private static let failingAsyncSetup = [
        Case(
            testDescription: "an operator that is not the compiled one",
            steps: #"""
                    Given the operator:
                      """
                      func firstOnly(_ source: LifetimeProbeSource<Int>) -> some AsyncSequence & Sendable {
                          source.prefix(2)
                      }
                      """

                """#,
            failingStep: "the operator:",
            message: "isn't firstOnly as KitFixtures+Async.swift has it"
        ),
        Case(
            testDescription: "an operator nobody compiled",
            steps: #"""
                    Given the operator:
                      """
                      func lastOnly(_ source: LifetimeProbeSource<Int>) -> some AsyncSequence & Sendable {
                          source.prefix(1)
                      }
                      """

                """#,
            failingStep: "the operator:",
            message: "No operator is called lastOnly"
        ),
        Case(
            testDescription: "no operator in the code",
            steps: #"""
                    Given the operator:
                      """
                      source.prefix(1)
                      """

                """#,
            failingStep: "the operator:",
            message: "declares no operator"
        ),
        Case(
            testDescription: "a source of words",
            steps: firstOnly + "    And a source that yields \"1, two\"\n",
            failingStep: #"a source that yields "1, two""#,
            message: "A source yields whole numbers"
        ),
        Case(
            testDescription: "a second source",
            steps: firstOnly + "    And a source that yields \"1\"\n    And sources of 1 to 6 random numbers\n",
            failingStep: "sources of 1 to 6 random numbers",
            message: "already says what the sources are"
        ),
        Case(
            testDescription: "a source with fewer elements than none",
            steps: firstOnly + "    And sources of -1 to 6 random numbers\n",
            failingStep: "sources of -1 to 6 random numbers",
            message: "can't yield fewer than 0"
        ),
        Case(
            testDescription: "a scheduling strategy there is not",
            steps: "    Given the option scheduling is \".random\"\n",
            failingStep: #"the option scheduling is ".random""#,
            message: "There is no scheduling strategy .random"
        ),
        Case(
            testDescription: "a threading model there is not",
            steps: "    Given the option threading is \".parallel\"\n",
            failingStep: #"the option threading is ".parallel""#,
            message: "There is no threading model .parallel"
        ),
        Case(
            testDescription: "a check of no operator",
            steps: "    Given a source that yields \"1\"\n    When the operator is checked\n",
            failingStep: "the operator is checked",
            message: "No operator yet"
        ),
        Case(
            testDescription: "a check with no source",
            steps: firstOnly + "    When the operator is checked with each seed from 1 to 2\n",
            failingStep: "the operator is checked with each seed from 1 to 2",
            message: "Nothing says what the operator's sources are"
        ),
        Case(
            testDescription: "a second check",
            steps: pausing + """
                    When the operator is checked
                    And the operator is checked with each seed from 1 to 2

                """,
            failingStep: "the operator is checked with each seed from 1 to 2",
            message: "already checked"
        ),
    ]

    private static let failingAsyncOutcomes = [
        Case(
            testDescription: "a passing operator that fails a law",
            steps: pausing + """
                    When the operator is checked
                    Then the check throws nothing

                """,
            failingStep: "the check throws nothing",
            message: "It threw for AsyncLifetime.finishedStaysFinished"
        ),
        Case(
            testDescription: "laws that hold for an operator that fails one",
            steps: pausing + """
                    When the operator is checked
                    Then these are all the laws checked, and they hold:
                      | law                                 |
                      | AsyncLifetime.finishedStaysFinished |

                """,
            failingStep: "these are all the laws checked, and they hold:",
            message: "The check threw for AsyncLifetime.finishedStaysFinished"
        ),
        Case(
            testDescription: "a list that leaves laws out",
            steps: firstOnly + """
                    And a source that yields "1"
                    When the operator is checked
                    Then these are all the laws checked, and they hold:
                      | law                                              |
                      | AsyncLifetime.releasesUpstreamWhenConsumerLeaves |

                """,
            failingStep: "these are all the laws checked, and they hold:",
            message: "the feature has 1 row, and the result has 5 rows"
        ),
    ]

    private static let failingAsyncRuns = [
        Case(
            testDescription: "no failing run where every run fails",
            steps: pausing + """
                    When the operator is checked with each seed from 1 to 2
                    Then no run fails

                """,
            failingStep: "no run fails",
            message: "2 of 2 runs failed"
        ),
        Case(
            testDescription: "no failing run before a check",
            steps: "    Then no run fails\n",
            failingStep: "no run fails",
            message: "hasn't been checked yet"
        ),
        Case(
            testDescription: "failing runs where none fails, with an empty list of laws",
            steps: firstOnly + """
                    And a source that yields "1"
                    When the operator is checked with each seed from 1 to 2
                    Then some runs fail, between them for just these laws:
                      | law |

                """,
            failingStep: "some runs fail, between them for just these laws:",
            message: "No run failed"
        ),
        Case(
            testDescription: "a law that never failed",
            steps: pausing + """
                    When the operator is checked with each seed from 1 to 2
                    Then some runs fail, between them for just these laws:
                      | law                                       |
                      | AsyncLifetime.cancellationReachesUpstream |
                      | AsyncLifetime.finishedStaysFinished       |

                """,
            failingStep: "some runs fail, between them for just these laws:",
            message: "the feature has 2 rows, and the result has 1 row"
        ),
        Case(
            testDescription: "words the report does not hold",
            steps: pausing + """
                    When the operator is checked with each seed from 1 to 2
                    Then the report of the first run that failed mentions "scheduling"

                """,
            failingStep: #"the report of the first run that failed mentions "scheduling""#,
            message: "The report is:"
        ),
        Case(
            testDescription: "a report where no run failed",
            steps: firstOnly + """
                    And a source that yields "1"
                    When the operator is checked with each seed from 1 to 2
                    Then the report of the first run that failed mentions ""

                """,
            failingStep: #"the report of the first run that failed mentions """#,
            message: "No run failed, of 2"
        ),
        Case(
            testDescription: "a replay where no run failed",
            steps: firstOnly + """
                    And a source that yields "1"
                    When the operator is checked with each seed from 1 to 2
                    And the first run that failed is replayed

                """,
            failingStep: "the first run that failed is replayed",
            message: "No run failed, of 2"
        ),
        Case(
            testDescription: "a refused replay that runs",
            steps: pausing + """
                    When the operator is checked with each seed from 1 to 2
                    And the first run that failed is replayed
                    Then the replay is refused, because it runs in another environment

                """,
            failingStep: "the replay is refused, because it runs in another environment",
            message: "The replay threw for AsyncLifetime.finishedStaysFinished, not a ReplayEnvironmentMismatch"
        ),
        Case(
            testDescription: "a replay that is refused",
            steps: pausing + """
                    When the operator is checked with each seed from 1 to 2
                    And the first run that failed is replayed with scheduling ".seeded"
                    Then the replay fails at the same trial, with the same counterexample

                """,
            failingStep: "the replay fails at the same trial, with the same counterexample",
            message: "The replay threw"
        ),
        Case(
            testDescription: "a replay before one",
            steps: pausing + """
                    When the operator is checked with each seed from 1 to 2
                    Then the replay fails at the same trial, with the same counterexample

                """,
            failingStep: "the replay fails at the same trial, with the same counterexample",
            message: "Nothing was replayed yet"
        ),
    ]
}
