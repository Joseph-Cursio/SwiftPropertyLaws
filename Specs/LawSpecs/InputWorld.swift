import Gherkin

/// What only the features about where a law's inputs come from set up.
final class InputWorld {
    private var space: ShownSpace?

    /// Gives the scenario its bounded space. A second would silently replace the first, so it fails.
    func show(_ source: String) throws {
        guard space == nil else {
            throw StepFailure("The scenario already has a space.")
        }
        space = try ShownCode.matching(source, among: InputCode.spaces).body()
    }

    func requireSpace() throws -> ShownSpace {
        guard let space else {
            throw StepFailure("No space yet: \"Given the space:\" comes before this.")
        }
        return space
    }
}
