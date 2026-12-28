import Gherkin
@testable import PropertyLawDiscoveryTool

/// What only the features about the discovery command and its advice set up.
final class AdvisoryWorld {
    /// What follows `swift package`, split at the spaces, in a scenario about a command that can't be read.
    var command: [String]?

    /// The message the command stops with, or `nil` if it can be read. The plugin reads it first, then the tool reads
    /// what the plugin passes on, and either may refuse it.
    func refusal() throws -> String? {
        guard let command else {
            throw StepFailure("No command yet: \"When the command is\" comes before this.")
        }
        do {
            let parsed = try ParsedArguments(arguments: Array(command.dropFirst()))
            guard parsed.subcommand == "discover", let target = parsed.target else {
                throw StepFailure("Only the plugin itself refuses this command, and no test can run that part.")
            }
            _ = try ToolInvocation(arguments: parsed.toolArguments(
                target: target,
                moduleName: target,
                outputPath: parsed.outputPath ?? DiscoveryWorld.outputPath,
                sourceFiles: ["Demo.swift"],
                contextFiles: []
            ))
            return nil
        } catch let error as PluginError {
            return error.description
        } catch let error as InvocationError {
            return error.description
        }
    }
}
