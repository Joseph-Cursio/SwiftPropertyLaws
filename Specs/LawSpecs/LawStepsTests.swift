import Gherkin
import Testing

/// The step definitions themselves. Each scenario here says something false about the code, or says it wrongly, so the
/// step that checks it must fail: if it passed, a feature that said the same would pass too, and the documentation
/// would be wrong unnoticed. The features themselves show that the steps don't always fail.
struct LawStepsTests {
    struct Case: Sendable, CustomTestStringConvertible {
        let testDescription: String
        /// The scenario's steps, indented as under `Scenario:`.
        let steps: String
        /// The text of the step that must stop it.
        let failingStep: String
        /// Words its failure must hold.
        let message: String
    }

    static let failing: [Case] = [
        failingForDiscovery, failingForCheck, failingForGenerator, failingForAdvisory, failingForKit,
        failingForVerdict, failingForInput, failingForLaw, failingForKitDefined, failingForAsync,
        failingForOwnTests,
    ].flatMap(\.self)

    @Test(arguments: failing)
    func theStepFails(_ glue: Case) async throws {
        let source = "Feature: F\n  Scenario: S\n" + glue.steps
        let pickle = try #require(PickleCompiler.compile(GherkinParser.parse(source, uri: "glue.feature")).first)
        let result = await ScenarioRunner(registry: try LawSteps.registry()) { LawWorld() }.run(pickle)
        let failure = try #require(result.failure, "It passed: \(result.steps.map(\.step.text))")
        #expect(failure.step.text == glue.failingStep)
        guard case let .failed(message) = failure.status else {
            Issue.record("Expected the step to fail, but it is \(failure.status).")
            return
        }
        #expect(message.contains(glue.message), "\(message)")
    }
}
