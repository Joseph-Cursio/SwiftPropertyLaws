/// What the steps that say which laws are broken must fail on.
extension LawStepsTests {
    static let failingForLawOutcomes: [Case] = [
        Case(
            testDescription: "a broken law where none is",
            steps: #"""
                    Given the type:
                      """
                      struct ShopAccount: Codable, Equatable, Sampled {
                          static let samples = [Self(name: "Ana", password: "tea4two")]

                          let name: String
                          let password: String

                          init(name: String, password: String) {
                              self.name = name
                              self.password = password
                          }

                          init(from decoder: any Decoder) throws {
                              let fields = try decoder.container(keyedBy: CodingKeys.self)
                              name = try fields.decode(String.self, forKey: .name)
                              password = "hidden"
                          }
                      }
                      """
                    And the round-trip mode ".partial(fields: [\.name])"
                    When the Codable round trip is checked
                    Then the broken laws are "none"

                """#,
            failingStep: #"the broken laws are "none""#,
            message: #"No law is broken"#
        ),
        Case(
            testDescription: "one broken law out of two",
            steps: #"""
                    Given the type:
                      """
                      struct LoginToken: Hashable, Sampled {
                          static let samples = [Self(number: 1)]

                          let number: Int

                          func hash(into hasher: inout Hasher) {
                              hasher.combine(UUID())
                          }
                      }
                      """
                    When the Hashable laws are checked
                    Then the broken laws are "Hashable.equalityConsistency"

                """#,
            failingStep: #"the broken laws are "Hashable.equalityConsistency""#,
            message: #"Hashable.equalityConsistency, Hashable.stabilityWithinProcess"#
        ),
        Case(
            testDescription: "a table with one broken law out of two",
            steps: #"""
                    Given the type:
                      """
                      struct LoginToken: Hashable, Sampled {
                          static let samples = [Self(number: 1)]

                          let number: Int

                          func hash(into hasher: inout Hasher) {
                              hasher.combine(UUID())
                          }
                      }
                      """
                    When the Hashable laws are checked
                    Then the broken laws are:
                      | law                          | tier   | the check |
                      | Hashable.equalityConsistency | Strict | throws    |

                """#,
            failingStep: #"the broken laws are:"#,
            message: #"+ | Hashable.stabilityWithinProcess | Conventional | warns"#
        ),
        Case(
            testDescription: "a warning described as a throw",
            steps: #"""
                    Given the type:
                      """
                      struct ShopAccount: Codable, Equatable, Sampled {
                          static let samples = [Self(name: "Ana", password: "tea4two")]

                          let name: String
                          let password: String

                          init(name: String, password: String) {
                              self.name = name
                              self.password = password
                          }

                          init(from decoder: any Decoder) throws {
                              let fields = try decoder.container(keyedBy: CodingKeys.self)
                              name = try fields.decode(String.self, forKey: .name)
                              password = "hidden"
                          }
                      }
                      """
                    When the Codable round trip is checked
                    Then the broken laws are:
                      | law                             | tier         | the check |
                      | Codable.roundTripFidelity[JSON] | Conventional | throws    |

                """#,
            failingStep: #"the broken laws are:"#,
            message: #"+ | Codable.roundTripFidelity[JSON] | Conventional | warns"#
        ),
        Case(
            testDescription: "a broken law under another tier",
            steps: #"""
                    Given the type:
                      """
                      struct ShopAccount: Codable, Equatable, Sampled {
                          static let samples = [Self(name: "Ana", password: "tea4two")]

                          let name: String
                          let password: String

                          init(name: String, password: String) {
                              self.name = name
                              self.password = password
                          }

                          init(from decoder: any Decoder) throws {
                              let fields = try decoder.container(keyedBy: CodingKeys.self)
                              name = try fields.decode(String.self, forKey: .name)
                              password = "hidden"
                          }
                      }
                      """
                    When the Codable round trip is checked
                    Then the broken laws are:
                      | law                             | tier      | the check |
                      | Codable.roundTripFidelity[JSON] | Heuristic | warns     |

                """#,
            failingStep: #"the broken laws are:"#,
            message: #"+ | Codable.roundTripFidelity[JSON] | Conventional | warns"#
        ),
        Case(
            testDescription: "an empty table of broken laws",
            steps: #"""
                    Given the value:
                      """
                      let sensorReadings: [Double] = [0, 1.5, .nan]
                      """
                    When the Collection laws are checked on sensorReadings with elementSameResult: floatSameResult
                    Then the broken laws are:
                      | law | tier | the check |

                """#,
            failingStep: #"the broken laws are:"#,
            message: #"No law is broken"#
        ),
        Case(
            testDescription: "a table of broken laws without the tier",
            steps: #"""
                    Given the type:
                      """
                      struct ShopAccount: Codable, Equatable, Sampled {
                          static let samples = [Self(name: "Ana", password: "tea4two")]

                          let name: String
                          let password: String

                          init(name: String, password: String) {
                              self.name = name
                              self.password = password
                          }

                          init(from decoder: any Decoder) throws {
                              let fields = try decoder.container(keyedBy: CodingKeys.self)
                              name = try fields.decode(String.self, forKey: .name)
                              password = "hidden"
                          }
                      }
                      """
                    When the Codable round trip is checked
                    Then the broken laws are:
                      | law                             |
                      | Codable.roundTripFidelity[JSON] |

                """#,
            failingStep: #"the broken laws are:"#,
            message: #"The table's columns are law and tier and the check"#
        ),
        Case(
            testDescription: "no broken law where one only warns",
            steps: #"""
                    Given the type:
                      """
                      struct ShopAccount: Codable, Equatable, Sampled {
                          static let samples = [Self(name: "Ana", password: "tea4two")]

                          let name: String
                          let password: String

                          init(name: String, password: String) {
                              self.name = name
                              self.password = password
                          }

                          init(from decoder: any Decoder) throws {
                              let fields = try decoder.container(keyedBy: CodingKeys.self)
                              name = try fields.decode(String.self, forKey: .name)
                              password = "hidden"
                          }
                      }
                      """
                    When the Codable round trip is checked
                    Then no law is broken

                """#,
            failingStep: #"no law is broken"#,
            message: #"These are broken: Codable.roundTripFidelity[JSON]"#
        ),
        Case(
            testDescription: "no broken law where one throws",
            steps: #"""
                    Given the value:
                      """
                      let sensorReadings: [Double] = [0, 1.5, .nan]
                      """
                    When the Comparable laws are checked on the elements of sensorReadings
                    Then no law is broken

                """#,
            failingStep: #"no law is broken"#,
            message: #"Comparable.totality, Equatable.reflexivity"#
        ),
        Case(
            testDescription: "no broken law before a check",
            steps: #"""
                    Then no law is broken

                """#,
            failingStep: #"no law is broken"#,
            message: #"No laws checked yet"#
        ),
        Case(
            testDescription: "no broken law where the check did not run",
            steps: #"""
                    Given the type:
                      """
                      struct RefundTotal: AdditiveArithmetic {
                          static let zero = Self(cents: 0)

                          let cents: Int

                          static func + (left: Self, right: Self) -> Self {
                              Self(cents: left.cents + right.cents)
                          }

                          static func - (left: Self, right: Self) -> Self {
                              Self(cents: max(0, left.cents - right.cents))
                          }
                      }
                      """
                    And a value made from every number from 0 to 3
                    When the AdditiveArithmetic laws are checked
                    Then no law is broken

                """#,
            failingStep: #"no law is broken"#,
            message: #"only take random values"#
        ),
        Case(
            testDescription: "the wrong near-miss",
            steps: #"""
                    Given the type:
                      """
                      struct ShopAccount: Codable, Equatable, Sampled {
                          static let samples = [Self(name: "Ana", password: "tea4two")]

                          let name: String
                          let password: String

                          init(name: String, password: String) {
                              self.name = name
                              self.password = password
                          }

                          init(from decoder: any Decoder) throws {
                              let fields = try decoder.container(keyedBy: CodingKeys.self)
                              name = try fields.decode(String.self, forKey: .name)
                              password = "hidden"
                          }
                      }
                      """
                    And the round-trip mode ".partial(fields: [\.name])"
                    When the Codable round trip is checked
                    Then the near-misses are:
                      | law                             | near-miss                        |
                      | Codable.roundTripFidelity[JSON] | field name: "tea4two" → "hidden" |

                """#,
            failingStep: #"the near-misses are:"#,
            message: #"+ | Codable.roundTripFidelity[JSON] | field password"#
        ),
        Case(
            testDescription: "near-misses in a mode that keeps none",
            steps: #"""
                    Given the type:
                      """
                      struct ShopAccount: Codable, Equatable, Sampled {
                          static let samples = [Self(name: "Ana", password: "tea4two")]

                          let name: String
                          let password: String

                          init(name: String, password: String) {
                              self.name = name
                              self.password = password
                          }

                          init(from decoder: any Decoder) throws {
                              let fields = try decoder.container(keyedBy: CodingKeys.self)
                              name = try fields.decode(String.self, forKey: .name)
                              password = "hidden"
                          }
                      }
                      """
                    When the Codable round trip is checked
                    Then the near-misses are:
                      | law                             | near-miss                            |
                      | Codable.roundTripFidelity[JSON] | field password: "tea4two" → "hidden" |

                """#,
            failingStep: #"the near-misses are:"#,
            message: #"the result has 0 rows"#
        ),
        Case(
            testDescription: "an empty table of near-misses",
            steps: #"""
                    Given the type:
                      """
                      struct ShopAccount: Codable, Equatable, Sampled {
                          static let samples = [Self(name: "Ana", password: "tea4two")]

                          let name: String
                          let password: String

                          init(name: String, password: String) {
                              self.name = name
                              self.password = password
                          }

                          init(from decoder: any Decoder) throws {
                              let fields = try decoder.container(keyedBy: CodingKeys.self)
                              name = try fields.decode(String.self, forKey: .name)
                              password = "hidden"
                          }
                      }
                      """
                    When the Codable round trip is checked
                    Then the near-misses are:
                      | law | near-miss |

                """#,
            failingStep: #"the near-misses are:"#,
            message: #"The table lists no near-miss"#
        ),
        Case(
            testDescription: "laws to suppress before a check",
            steps: #"""
                    Then a suppression can name every law that ran

                """#,
            failingStep: #"a suppression can name every law that ran"#,
            message: #"No laws checked yet"#
        ),
        Case(
            testDescription: "laws to suppress where the check gave no results",
            steps: #"""
                    Given the value:
                      """
                      let sensorReadings: [Double] = [0, 1.5, .nan]
                      """
                    When the Collection laws are checked on sensorReadings
                    Then a suppression can name every law that ran

                """#,
            failingStep: #"a suppression can name every law that ran"#,
            message: #"returned no results"#
        ),
    ]
}
