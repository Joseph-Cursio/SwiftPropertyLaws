import Testing

/// What the steps of the features about generators must fail on.
extension LawStepsTests {
    /// The one failure of "the generated file declares every function its generators call" that no source file gives
    /// but by a bug in discovery.
    @Test
    func aFunctionCalledAndNotDeclaredIsFound() {
        let functions = GeneratorNames(in: """
            func __genLeaf() {}
            checkEquatablePropertyLaws(for: Tree.self, using: zip(__genLeaf(), __genTree(4)).map { Tree($0) })
            """)
        #expect(functions.called == ["__genLeaf", "__genTree"])
        #expect(functions.declared == ["__genLeaf"])
    }

    /// The one failure of "what discovery makes {word} from uses no undeclared variable" that isn't about the type.
    @Test
    func aVariableIsFoundAndNothingElseIs() {
        let names = GeneratorNames(in: """
            zip(Gen<Tag>.always(.red), Tag.gen(), __genTree(budget - 1).array(of: 0...size)).map { Tree($0.0) }
            """)
        #expect(names.variables == ["budget", "size"])
    }

    static let failingForGenerator = failingForMade + failingForNotMade + failingForGeneratorsInTheFile

    private static let failingForMade: [Case] = [
        Case(
            testDescription: "a wrong generator",
            steps: #"""
                    Given the source file:
                      """
                      struct Money: Equatable { let cents: Int }
                      """
                    Then discovery and the macro both make Money from:
                      """
                      Gen<Int>.int(in: 0...9).map { Money(cents: $0) }
                      """

                """#,
            failingStep: #"discovery and the macro both make Money from:"#,
            message: "What Discovery makes Money from"
        ),
        Case(
            testDescription: "one generator, where the macro writes another",
            steps: #"""
                    Given the source file "Money.swift":
                      """
                      struct Money: Equatable { let cents: Int }
                      """
                    And the source file "Gen.swift":
                      """
                      extension Money { static func gen() -> Int { 0 } }
                      """
                    Then discovery and the macro both make Money from:
                      """
                      Money.gen()
                      """

                """#,
            failingStep: #"discovery and the macro both make Money from:"#,
            message: "What The macro makes Money from"
        ),
        Case(
            testDescription: "a missing generator that reads like your own",
            steps: #"""
                    Given the source file:
                      """
                      struct Theme: Equatable { let accent: NSColor }
                      """
                    Then discovery and the macro both make Theme from:
                      """
                      Theme.gen()
                      """

                """#,
            failingStep: #"discovery and the macro both make Theme from:"#,
            message: "Discovery finds no generator for Theme"
        ),
        Case(
            testDescription: "a type with no check",
            steps: #"""
                    Given the source file:
                      """
                      struct Money: Equatable { let cents: Int }
                      """
                    Then discovery and the macro both make Price from:
                      """
                      Gen<Int>.int().map { Money(cents: $0) }
                      """

                """#,
            failingStep: #"discovery and the macro both make Price from:"#,
            message: "Discovery writes no check of Price. It checks: Money."
        ),
        Case(
            testDescription: "a wrong generator from discovery",
            steps: #"""
                    Given the source file:
                      """
                      struct Money: Equatable { let cents: Int }
                      """
                    Then discovery makes Money from:
                      """
                      Money.gen()
                      """

                """#,
            failingStep: #"discovery makes Money from:"#,
            message: "What Discovery makes Money from"
        ),
        Case(
            testDescription: "a wrong generator from the macro",
            steps: #"""
                    Given the source file:
                      """
                      struct Money: Equatable { let cents: Int }
                      """
                    Then the macro makes Money from:
                      """
                      Money.gen()
                      """

                """#,
            failingStep: #"the macro makes Money from:"#,
            message: "What The macro makes Money from"
        ),
        Case(
            testDescription: "the macro on a nested type",
            steps: #"""
                    Given the source file:
                      """
                      struct Order: Equatable { struct Line: Equatable { let id: Int } }
                      """
                    Then the macro makes Order.Line from:
                      """
                      Gen<Int>.int()
                      """

                """#,
            failingStep: #"the macro makes Order.Line from:"#,
            message: "No file of the target declares Order.Line at the top level"
        ),
        Case(
            testDescription: "the macro on a type it has no law for",
            steps: #"""
                    Given the source file:
                      """
                      struct Money { let cents: Int }
                      struct Price: Equatable { let cents: Int }
                      """
                    Then the macro makes Money from:
                      """
                      Gen<Int>.int().map { Money(cents: $0) }
                      """

                """#,
            failingStep: #"the macro makes Money from:"#,
            message: "The macro writes no check of Money. It checks: none."
        ),
        Case(
            testDescription: "the variables of a type with no check",
            steps: #"""
                    Given the source file:
                      """
                      struct Money: Equatable { let cents: Int }
                      """
                    Then what discovery makes Price from uses no undeclared variable

                """#,
            failingStep: #"what discovery makes Price from uses no undeclared variable"#,
            message: "Discovery writes no check of Price. It checks: Money."
        ),
        Case(
            testDescription: "a constant that is said to vary",
            steps: #"""
                    Given the source file:
                      """
                      struct AllOrders: Equatable {}
                      """
                    Then neither discovery nor the macro makes every AllOrders the same

                """#,
            failingStep: #"neither discovery nor the macro makes every AllOrders the same"#,
            message: "Discovery makes every AllOrders the same"
        ),
    ]

    private static let failingForGeneratorsInTheFile: [Case] = [
        Case(
            testDescription: "a line without its comment",
            steps: #"""
                    Given the source file:
                      """
                      struct Theme: Equatable { let accent: NSColor }
                      """
                    Then the line for Theme that discovery and the macro both write is:
                      """
                      using: Theme.gen()
                      """

                """#,
            failingStep: #"the line for Theme that discovery and the macro both write is:"#,
            message: "The line Discovery writes"
        ),
        Case(
            testDescription: "a line for a type with none",
            steps: #"""
                    Given the source file:
                      """
                      struct Theme: Equatable { let accent: NSColor }
                      """
                    Then the line for Money that discovery and the macro both write is:
                      """
                      using: Money.gen()
                      """

                """#,
            failingStep: #"the line for Money that discovery and the macro both write is:"#,
            message: "actual:   []"
        ),
        Case(
            testDescription: "an import the file has not got",
            steps: #"""
                    Given the source file:
                      """
                      struct Money: Equatable { let cents: Int }
                      """
                    Then the generated file imports Shop

                """#,
            failingStep: #"the generated file imports Shop"#,
            message: "import Testing, import PropertyLawKit, @testable import Demo"
        ),
        Case(
            testDescription: "the module under test, which is imported another way",
            steps: #"""
                    Given the source file:
                      """
                      struct Money: Equatable { let cents: Int }
                      """
                    Then the generated file imports Demo

                """#,
            failingStep: #"the generated file imports Demo"#,
            message: "It has only these imports"
        ),
        Case(
            testDescription: "functions to declare where none is called",
            steps: #"""
                    Given the source file:
                      """
                      struct Money: Equatable { let cents: Int }
                      """
                    Then the generated file declares every function its generators call

                """#,
            failingStep: #"the generated file declares every function its generators call"#,
            message: "Its generators call no function"
        ),
    ]
}
