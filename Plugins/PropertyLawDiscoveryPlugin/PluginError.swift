/// Free of `PackagePlugin` for the same reason as `ParsedArguments`, which
/// throws it: `Tests/PropertyLawDiscoveryPluginTests` compiles this file too.
enum PluginError: Error, Equatable, CustomStringConvertible {
    case missingSubcommand
    case unknownSubcommand(String)
    /// A flag the command can't do without isn't there.
    case missingFlag(String)
    /// A flag is there, and the value after it isn't.
    case missingValue(String)
    case unknownArgument(String)
    case unknownTarget(String)
    /// The tool stopped with this error.
    case toolStopped(String)
    /// The tool failed, and didn't say why in a way the plugin can pass on.
    case toolFailed(status: Int32)
    case toolCrashed(signal: Int32)

    /// What the end of the tool means for the command, or `nil` if it went well.
    ///
    /// - Parameters:
    ///   - toolStatus: the exit status, or the number of the signal that ended the tool.
    ///   - crashed: whether a signal ended it.
    ///   - errorOutput: all that it wrote to standard error.
    init?(toolStatus: Int32, crashed: Bool, errorOutput: String) {
        let prefix = "error: "
        if crashed {
            self = .toolCrashed(signal: toolStatus)
        } else if toolStatus == 0 {
            return nil
        } else if errorOutput.hasPrefix(prefix) {
            // SwiftPM puts the same word before a plugin's error.
            let message = errorOutput.dropFirst(prefix.count)
            self = .toolStopped(String(message.hasSuffix("\n") ? message.dropLast() : message))
        } else {
            self = .toolFailed(status: toolStatus)
        }
    }

    var description: String {
        switch self {
        case .missingSubcommand:
            return "missing subcommand. Try: swift package propertylawcheck discover --target <name>"

        case .unknownSubcommand(let name):
            return "unknown subcommand: \(name). Available: discover"

        case .missingFlag(let flag):
            return "missing required flag \(flag)"

        case .missingValue(let flag):
            return "missing value for \(flag)"

        case .unknownArgument(let arg):
            return "unknown argument: \(arg)"

        case .unknownTarget(let name):
            return "no target named \(name) in this package"

        case .toolStopped(let message):
            return message

        case .toolFailed(let status):
            return "PropertyLawDiscoveryTool exited with status \(status)"

        case .toolCrashed(let signal):
            return "PropertyLawDiscoveryTool crashed (signal \(signal))"
        }
    }
}
