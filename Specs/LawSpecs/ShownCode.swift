import Gherkin

/// Code a feature shows, compiled into this target so that a scenario can run it. Its text is read from the source
/// file it is written in, so a feature can't show one call while its scenario runs another.
struct ShownCode<Body: Sendable>: Sendable {
    let body: Body
    private let file: String
    private let line: Int

    init(_ body: Body, file: String, line: Int) {
        self.body = body
        self.file = file
        self.line = line
    }

    /// The one of `all` whose text is `shown`.
    static func matching(_ shown: String, among all: [Self]) throws -> Self {
        let wanted = CodeText.lines(of: shown)
        try expect(!wanted.isEmpty, "There is no code here.")
        var texts: [String: [Int: [String]]] = [:]
        for source in Set(all.map(\.file)) {
            texts[source] = try CodeText.closures(inFile: source)
        }
        let matches = all.filter { texts[$0.file]?[$0.line] == wanted }
        guard let match = matches.first else {
            throw StepFailure("""
                This code isn't compiled: add it to InputCode in Specs/LawSpecs/Fixtures, word for word.
                """)
        }
        try expect(matches.count == 1, "InputCode has this code \(matches.count) times.")
        return match
    }
}
