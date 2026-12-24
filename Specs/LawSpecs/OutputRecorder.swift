@testable import PropertyLawDiscoveryTool

/// Keeps what the tool prints, rather than printing it among the test results.
final class OutputRecorder {
    private(set) var standardOutput = ""
    private(set) var standardError = ""

    var output: ToolOutput {
        ToolOutput(
            writeStandardOutput: { self.standardOutput += $0 },
            writeStandardError: { self.standardError += $0 }
        )
    }
}
