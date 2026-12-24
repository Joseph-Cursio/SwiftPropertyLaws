import Gherkin
import PropertyLawKit

/// What only the features about what the standard library's laws catch set up.
final class LibraryLawWorld {
    /// The standard library value the scenario shows.
    private(set) var value: LibraryValue?
    var codec = LibraryCodec.json
    var mode = LibraryMode.strict

    /// Gives the scenario its value. A second would silently replace the first, so it fails.
    func show(_ source: String) throws {
        guard value == nil else {
            throw StepFailure("The scenario already has a value.")
        }
        value = try LibraryValue.shown(in: source)
    }

    /// The scenario's value, if `name` is what it is called.
    func requireValue(named name: String) throws -> LibraryValue {
        guard let value else {
            throw StepFailure("No value yet: \"Given the value:\" comes before this.")
        }
        try expect(value.name == name, "The value the scenario shows is \(value.name), not \(name).")
        return value
    }
}
