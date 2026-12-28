@testable import PropertyLawDiscoveryTool
import Testing

/// An error that left `main()` stopped the process with a trap, which buried
/// the message in a crash. It is printed now (issue #162).
struct ToolErrorTests {

    @Test func aWrongLevelIsAnErrorOnOneLine() {
        let captured = CapturedOutput()
        let status = PropertyLawDiscoveryTool.exitStatus(
            arguments: ["--target", "Module", "--output", "out.swift", "--advisory-min", "strong"],
            output: captured.output
        )
        #expect(status == 1)
        #expect(captured.standardOutput.isEmpty)
        #expect(captured.standardError
            == "error: invalid value 'strong' for --advisory-min; allowed: low | medium | high\n")
    }

    /// Foundation's errors print as code, with a domain, a number and a dictionary.
    @Test func aFileThatCannotBeWrittenIsAnErrorForAReader() throws {
        let fixture = try Fixture(files: ["Price.swift": "struct Price: Equatable { var cents: Int }"])
        defer { fixture.remove() }
        let captured = CapturedOutput()
        // A file stands where the output's directory should be.
        let status = PropertyLawDiscoveryTool.exitStatus(
            arguments: fixture.arguments(output: fixture.path("Price.swift/Out.swift")),
            output: captured.output
        )
        #expect(status == 1)
        #expect(captured.standardError.hasPrefix("error: "))
        #expect(captured.standardError.contains("Price.swift"))
        #expect(!captured.standardError.contains("Domain"))
        #expect(captured.standardError.filter { $0 == "\n" }.count == 1)
    }

    @Test func aRunThatWorksEndsWithZero() throws {
        let fixture = try Fixture(files: ["Price.swift": "struct Price: Equatable { var cents: Int }"])
        defer { fixture.remove() }
        let captured = CapturedOutput()
        let status = PropertyLawDiscoveryTool.exitStatus(
            arguments: fixture.arguments(output: fixture.path("Out.swift")),
            output: captured.output
        )
        #expect(status == 0)
        #expect(captured.standardError.isEmpty)
        #expect(captured.standardOutput.contains("types detected: 1"))
    }
}
