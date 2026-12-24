/// What the steps of the features about the discovery command and its advice must fail on.
extension LawStepsTests {
    static let failingForAdvisory = failingForAdvice + failingForCommand

    static let failingForAdvice: [Case] = [
        Case(
            testDescription: "advice that reads otherwise",
            steps: #"""
                    Given the source file:
                      """
                      struct Price { static func == (first: Price, second: Price) -> Bool { true } }
                      """
                    When discovery runs with "--advisory"
                    Then discovery prints this advice:
                      """
                      PropertyLawDiscoveryTool: 1 advisory suggestion(s):
                      """

                """#,
            failingStep: "discovery prints this advice:",
            message: "Price defines `static func ==`"
        ),
        Case(
            testDescription: "no advice where there is some",
            steps: #"""
                    Given the source file:
                      """
                      struct Price { static func == (first: Price, second: Price) -> Bool { true } }
                      """
                    When discovery runs with "--advisory"
                    Then discovery prints no advice

                """#,
            failingStep: "discovery prints no advice",
            message: "but does not declare Equatable"
        ),
        Case(
            testDescription: "no advice from a run nobody asked for any",
            steps: #"""
                    Given the source file:
                      """
                      struct Price { static func == (first: Price, second: Price) -> Bool { true } }
                      """
                    Then discovery prints no advice

                """#,
            failingStep: "discovery prints no advice",
            message: "has not run with a flag about advice"
        ),
        Case(
            testDescription: "another protocol than the one suggested",
            steps: #"""
                    Given the source file:
                      """
                      struct Price { static func == (first: Price, second: Price) -> Bool { true } }
                      """
                    When discovery runs with "--advisory"
                    Then discovery suggests these conformances:
                      | type | defines | protocol |
                      | Price | `static func ==` | Hashable |

                """#,
            failingStep: "discovery suggests these conformances:",
            message: "+ | Price | `static func ==` | Equatable"
        ),
        Case(
            testDescription: "a conformance the table leaves out",
            steps: #"""
                    Given the source file:
                      """
                      struct Price { static func == (first: Price, second: Price) -> Bool { true } }
                      """
                    When discovery runs with "--advisory"
                    Then discovery suggests these conformances:
                      | type | defines | protocol |

                """#,
            failingStep: "discovery suggests these conformances:",
            message: "the feature has 0 rows, and the result has 1 row"
        ),
        Case(
            testDescription: "a table of conformances with other columns",
            steps: #"""
                    Given the source file:
                      """
                      struct Price { static func == (first: Price, second: Price) -> Bool { true } }
                      """
                    When discovery runs with "--advisory"
                    Then discovery suggests these conformances:
                      | type | protocol |
                      | Price | Equatable |

                """#,
            failingStep: "discovery suggests these conformances:",
            message: "The table's columns are type and defines and protocol"
        ),
        Case(
            testDescription: "conformances from a run without `--advisory`",
            steps: #"""
                    Given the source file:
                      """
                      struct Price { static func == (first: Price, second: Price) -> Bool { true } }
                      """
                    Then discovery suggests these conformances:
                      | type | defines | protocol |

                """#,
            failingStep: "discovery suggests these conformances:",
            message: #"only when it runs with "--advisory""#
        ),
        Case(
            testDescription: "no conformance where one is suggested",
            steps: #"""
                    Given the source file:
                      """
                      struct Price { static func == (first: Price, second: Price) -> Bool { true } }
                      """
                    When discovery runs with "--advisory"
                    Then discovery suggests no conformance

                """#,
            failingStep: "discovery suggests no conformance",
            message: "It suggests Equatable for Price"
        ),
        Case(
            testDescription: "no conformance from a run without `--advisory`",
            steps: #"""
                    Given the source file:
                      """
                      struct Price { static func == (first: Price, second: Price) -> Bool { true } }
                      """
                    When discovery runs with "--advisory-min low"
                    Then discovery suggests no conformance

                """#,
            failingStep: "discovery suggests no conformance",
            message: #"only when it runs with "--advisory""#
        ),
        Case(
            testDescription: "a round trip the wrong way round",
            steps: #"""
                    Given the source file:
                      """
                      enum OrderCoder {
                        static func encode(_ order: Order) -> Data { order.data }
                        static func decode(_ data: Data) -> Order { Order(data: data) }
                      }
                      """
                    When discovery runs with "--advisory"
                    Then discovery suggests these round trips:
                      | in | property | confidence |
                      | OrderCoder | encode(decode(x)) == x | high |

                """#,
            failingStep: "discovery suggests these round trips:",
            message: "+ | OrderCoder | decode(encode(x)) == x | high"
        ),
        Case(
            testDescription: "a round trip with another confidence",
            steps: #"""
                    Given the source file:
                      """
                      enum OrderCoder {
                        static func encode(_ order: Order) -> Data { order.data }
                        static func decode(_ data: Data) -> Order { Order(data: data) }
                      }
                      """
                    When discovery runs with "--advisory"
                    Then discovery suggests these round trips:
                      | in | property | confidence |
                      | OrderCoder | decode(encode(x)) == x | low |

                """#,
            failingStep: "discovery suggests these round trips:",
            message: "+ | OrderCoder | decode(encode(x)) == x | high"
        ),
        Case(
            testDescription: "a round trip the table leaves out",
            steps: #"""
                    Given the source file:
                      """
                      enum OrderCoder {
                        static func encode(_ order: Order) -> Data { order.data }
                        static func decode(_ data: Data) -> Order { Order(data: data) }
                      }
                      """
                    When discovery runs with "--advisory"
                    Then discovery suggests these round trips:
                      | in | property | confidence |

                """#,
            failingStep: "discovery suggests these round trips:",
            message: "the feature has 0 rows, and the result has 1 row"
        ),
        Case(
            testDescription: "no round trip where one is suggested",
            steps: #"""
                    Given the source file:
                      """
                      enum OrderCoder {
                        static func encode(_ order: Order) -> Data { order.data }
                        static func decode(_ data: Data) -> Order { Order(data: data) }
                      }
                      """
                    When discovery runs with "--advisory"
                    Then discovery suggests no round trip

                """#,
            failingStep: "discovery suggests no round trip",
            message: "It suggests decode(encode(x)) == x in OrderCoder"
        ),
        Case(
            testDescription: "no round trip from a run without `--advisory`",
            steps: #"""
                    Given the source file:
                      """
                      enum OrderCoder {
                        static func encode(_ order: Order) -> Data { order.data }
                        static func decode(_ data: Data) -> Order { Order(data: data) }
                      }
                      """
                    Then discovery suggests no round trip

                """#,
            failingStep: "discovery suggests no round trip",
            message: #"only when it runs with "--advisory""#
        ),
    ]
}
