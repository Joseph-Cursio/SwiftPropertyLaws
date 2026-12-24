/// One run of the discovery tool.
struct DiscoveryRun {
    /// The generated file.
    let generated: String
    let standardOutput: String
    let standardError: String

    /// The tests of the generated file, in its order.
    var tests: [GeneratedTest] { GeneratedTest.tests(in: generated) }
}
