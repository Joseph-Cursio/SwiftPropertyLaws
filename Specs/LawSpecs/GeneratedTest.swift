import SwiftParser

/// One law test that the discovery tool or `@PropertyLawSuite` wrote, read back from the Swift it wrote.
struct GeneratedTest: Equatable {
    /// The type it checks, as the test names it: the `for:` argument.
    let type: String
    /// The protocol whose laws it checks: `Hashable` for `checkHashablePropertyLaws`.
    let check: String
    /// The `using:` argument, on one line.
    let generator: String

    /// Every law check called in `source`, in order.
    static func tests(in source: String) -> [Self] {
        let finder = CheckFinder(viewMode: .sourceAccurate)
        finder.walk(Parser.parse(source: source))
        return finder.tests
    }

    /// The types checked, each once and in order, with the protocols checked for it.
    static func checksByType(_ tests: [Self]) -> [(type: String, checks: [String])] {
        tests.reduce(into: []) { result, test in
            if let index = result.firstIndex(where: { $0.type == test.type }) {
                result[index].checks.append(test.check)
            } else {
                result.append((test.type, [test.check]))
            }
        }
    }
}
