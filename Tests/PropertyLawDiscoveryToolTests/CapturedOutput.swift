@testable import PropertyLawDiscoveryTool

/// Collects what `run` writes to each stream.
final class CapturedOutput {
    var standardOutput = ""
    var standardError = ""

    var output: ToolOutput {
        ToolOutput(
            writeStandardOutput: { self.standardOutput += $0 },
            writeStandardError: { self.standardError += $0 }
        )
    }
}
