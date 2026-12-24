/// What the steps of the features about what the standard library's laws catch must fail on.
extension LawStepsTests {
    static let failingForLaw = failingForLawSetup + failingForLawOutcomes

    private static let failingForLawSetup: [Case] = [
        Case(
            testDescription: "a value that is not the compiled one",
            steps: #"""
                    Given the value:
                      """
                      let measuredLengths = [0.1, 0.2, 0.4]
                      """

                """#,
            failingStep: #"the value:"#,
            message: #"isn't measuredLengths as LibraryValue+Shown.swift has it"#
        ),
        Case(
            testDescription: "a value nobody compiled",
            steps: #"""
                    Given the value:
                      """
                      let lengths = [0.1, 0.2, 0.3]
                      """

                """#,
            failingStep: #"the value:"#,
            message: #"No value is called lengths"#
        ),
        Case(
            testDescription: "a value that is not a constant",
            steps: #"""
                    Given the value:
                      """
                      func measuredLengths() {}
                      """

                """#,
            failingStep: #"the value:"#,
            message: #"declares 0 constants"#
        ),
        Case(
            testDescription: "two values",
            steps: #"""
                    Given the value:
                      """
                      let measuredLengths = [0.1, 0.2, 0.3]
                      """
                    And the value:
                      """
                      let measuredLengths = [0.1, 0.2, 0.3]
                      """

                """#,
            failingStep: #"the value:"#,
            message: #"already has a value"#
        ),
        Case(
            testDescription: "a check on a value under another name",
            steps: #"""
                    Given the value:
                      """
                      let measuredLengths = [0.1, 0.2, 0.3]
                      """
                    When the AdditiveArithmetic laws are checked on the elements of measuredWeights

                """#,
            failingStep: #"the AdditiveArithmetic laws are checked on the elements of measuredWeights"#,
            message: #"is measuredLengths, not measuredWeights"#
        ),
        Case(
            testDescription: "a check on a value nobody gave",
            steps: #"""
                    When the Collection laws are checked on sensorReadings

                """#,
            failingStep: #"the Collection laws are checked on sensorReadings"#,
            message: #"No value yet"#
        ),
        Case(
            testDescription: "a check the value has not got",
            steps: #"""
                    Given the value:
                      """
                      let sensorReadings: [Double] = [0, 1.5, .nan]
                      """
                    When the SetAlgebra laws are checked on sensorReadings

                """#,
            failingStep: #"the SetAlgebra laws are checked on sensorReadings"#,
            message: #"There is: Collection."#
        ),
        Case(
            testDescription: "a check its elements have not got",
            steps: #"""
                    Given the value:
                      """
                      let sensorReadings: [Double] = [0, 1.5, .nan]
                      """
                    When the Collection laws are checked on the elements of sensorReadings

                """#,
            failingStep: #"the Collection laws are checked on the elements of sensorReadings"#,
            message: #"There is: Comparable."#
        ),
        Case(
            testDescription: "a check with floatSameResult the value has not got",
            steps: #"""
                    Given the value:
                      """
                      let customerNumbers = 0 ..< 150_000
                      """
                    When the Collection laws are checked on customerNumbers with elementSameResult: floatSameResult

                """#,
            failingStep: #"the Collection laws are checked on customerNumbers with elementSameResult: floatSameResult"#,
            message: #"There is: none."#
        ),
        Case(
            testDescription: "numbers beside a value",
            steps: #"""
                    Given the value:
                      """
                      let sensorReadings: [Double] = [0, 1.5, .nan]
                      """
                    And a value made from every number from 0 to 3
                    When the Collection laws are checked on sensorReadings

                """#,
            failingStep: #"the Collection laws are checked on sensorReadings"#,
            message: #"the numbers would go unused"#
        ),
        Case(
            testDescription: "numbers beside a round trip",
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
                    And a value made from every number from 0 to 3
                    When the Codable round trip is checked

                """#,
            failingStep: #"the Codable round trip is checked"#,
            message: #"the numbers would go unused"#
        ),
        Case(
            testDescription: "a codec there is not",
            steps: #"""
                    Given the codec ".xml"

                """#,
            failingStep: #"the codec ".xml""#,
            message: #"There is no codec .xml here"#
        ),
        Case(
            testDescription: "a round-trip mode there is not",
            steps: #"""
                    Given the round-trip mode ".loose"

                """#,
            failingStep: #"the round-trip mode ".loose""#,
            message: #"There is no mode .loose"#
        ),
        Case(
            testDescription: "a codec for a check that ignores it",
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
                    And the codec ".minimal"

                """#,
            failingStep: #"the codec ".minimal""#,
            message: #"LoginToken has no Codable round trip here"#
        ),
        Case(
            testDescription: "a round-trip mode for a check that ignores it",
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
                    And the round-trip mode ".partial(fields: [])"

                """#,
            failingStep: #"the round-trip mode ".partial(fields: [])""#,
            message: #"LoginToken has no Codable round trip here"#
        ),
        Case(
            testDescription: "a codec before the type",
            steps: #"""
                    Given the codec ".minimal"

                """#,
            failingStep: #"the codec ".minimal""#,
            message: #"No type yet"#
        ),
        Case(
            testDescription: "a listed field that is not a key path",
            steps: #"""
                    Given the round-trip mode ".partial(fields: [name])"

                """#,
            failingStep: #"the round-trip mode ".partial(fields: [name])""#,
            message: #"name isn't a key path"#
        ),
        Case(
            testDescription: "a listed field the type has not got",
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
                    And the round-trip mode ".partial(fields: [\.email])"
                    When the Codable round trip is checked

                """#,
            failingStep: #"the Codable round trip is checked"#,
            message: #"no field email here. It has: name, password."#
        ),
        Case(
            testDescription: "a comparison the type has not got",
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
                    And the round-trip mode ".semantic(equivalent: isSame)"
                    When the Codable round trip is checked

                """#,
            failingStep: #"the Codable round trip is checked"#,
            message: #"ShopAccount has no isSame"#
        ),
        Case(
            testDescription: "a round trip of no type",
            steps: #"""
                    When the Codable round trip is checked

                """#,
            failingStep: #"the Codable round trip is checked"#,
            message: #"No type yet"#
        ),
        Case(
            testDescription: "a round trip of a type that has none",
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
                    When the Codable round trip is checked

                """#,
            failingStep: #"the Codable round trip is checked"#,
            message: #"LoginToken has no Codable round trip here"#
        ),
    ]
}
