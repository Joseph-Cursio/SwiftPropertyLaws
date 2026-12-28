import Testing

/// What the plugin makes of the way the tool ended (issue #162).
struct ToolFailureTests {

    @Test func aToolThatEndsWellIsNoError() {
        #expect(PluginError(toolStatus: 0, crashed: false, errorOutput: "") == nil)
        // The advisory notes go to standard error, and are no failure.
        #expect(PluginError(toolStatus: 0, crashed: false, errorOutput: "note: Price\n") == nil)
        #expect(PluginError(toolStatus: 0, crashed: false, errorOutput: "error: no\n") == nil)
    }

    /// SwiftPM writes `error: ` before the description, so the plugin leaves it out.
    @Test func theToolsErrorBecomesThePlugins() {
        let failure = PluginError(toolStatus: 1, crashed: false, errorOutput: "error: invalid value 'strong'\n")
        #expect(failure == .toolStopped("invalid value 'strong'"))
        #expect(failure?.description == "invalid value 'strong'")
    }

    @Test(arguments: ["", "dyld: no\n", "warning: twice\nerror: late\n"])
    func withoutAnErrorToPassOnItNamesTheStatus(errorOutput: String) {
        let failure = PluginError(toolStatus: 3, crashed: false, errorOutput: errorOutput)
        #expect(failure?.description == "PropertyLawDiscoveryTool exited with status 3")
    }

    @Test func aCrashIsNotAStatus() {
        let failure = PluginError(toolStatus: 5, crashed: true, errorOutput: "error: early\nFatal error\n")
        #expect(failure?.description == "PropertyLawDiscoveryTool crashed (signal 5)")
    }
}
