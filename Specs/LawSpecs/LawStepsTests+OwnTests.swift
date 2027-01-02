/// What the steps of the feature about `withJobOrders` must fail on.
extension LawStepsTests {
    /// A test body that passes in every order.
    private static let passing = #"""
            Given the test body:
              """
              func pausesForAnHour(_ clock: LawClock) async throws {
                  let start = clock.now
                  try await clock.sleep(for: .seconds(3_600))
                  #expect(start.duration(to: clock.now) == .seconds(3_600))
              }
              """

        """#

    /// A test body that fails in the default order, which has no seed.
    private static let failingAtOnce = #"""
            Given the test body:
              """
              func leavesAReader(_ clock: LawClock) async throws {
                  let mailbox = Mailbox()
                  Task { await mailbox.read() }
                  try await clock.sleep(for: .seconds(1))
              }
              """

        """#

    static let failingForOwnTests = [
        Case(
            testDescription: "a test body that is not the compiled one",
            steps: #"""
                    Given the test body:
                      """
                      func pausesForReal(_: LawClock) async throws {
                          try await Task.sleep(for: .milliseconds(20))
                      }
                      """

                """#,
            failingStep: "the test body:",
            message: "isn't pausesForReal as KitFixtures+OwnTests.swift has it"
        ),
        Case(
            testDescription: "a test body nobody compiled",
            steps: #"""
                    Given the test body:
                      """
                      func pausesForADay(_ clock: LawClock) async throws {}
                      """

                """#,
            failingStep: "the test body:",
            message: "No test body is called pausesForADay"
        ),
        Case(
            testDescription: "no function in the code",
            steps: #"""
                    Given the test body:
                      """
                      try await clock.sleep(for: .seconds(1))
                      """

                """#,
            failingStep: "the test body:",
            message: "declares 0 functions"
        ),
        Case(
            testDescription: "a second test body",
            steps: passing + failingAtOnce.replacing("Given", with: "And"),
            failingStep: "the test body:",
            message: "already has a test body"
        ),
        Case(
            testDescription: "a run of no test body",
            steps: "    When the test runs in the default order\n",
            failingStep: "the test runs in the default order",
            message: "No test body yet"
        ),
        Case(
            testDescription: "a result before a run",
            steps: passing + "    Then the test passes\n",
            failingStep: "the test passes",
            message: "hasn't run yet"
        ),
        Case(
            testDescription: "a passing test that fails",
            steps: failingAtOnce + """
                    When the test runs in the default order
                    Then the test passes

                """,
            failingStep: "the test passes",
            message: "was still waiting"
        ),
        Case(
            testDescription: "a failing test that passes",
            steps: passing + """
                    When the test runs in the default order and 2 seeded ones
                    Then the test fails with a message that mentions ""

                """,
            failingStep: #"the test fails with a message that mentions """#,
            message: "The test passed"
        ),
        Case(
            testDescription: "words the message does not hold",
            steps: failingAtOnce + """
                    When the test runs in the default order
                    Then the test fails with a message that mentions "It got stuck"

                """,
            failingStep: #"the test fails with a message that mentions "It got stuck""#,
            message: "The message is:"
        ),
        Case(
            testDescription: "a replay of the default order",
            steps: failingAtOnce + """
                    When the test runs in the default order
                    And the seed in the message runs alone

                """,
            failingStep: "the seed in the message runs alone",
            message: "names no seed"
        ),
        Case(
            testDescription: "a run that takes no time at all",
            steps: passing + """
                    When the test runs in the default order
                    Then it took less than 0 seconds

                """,
            failingStep: "it took less than 0 seconds",
            message: "It took"
        ),
    ]
}
