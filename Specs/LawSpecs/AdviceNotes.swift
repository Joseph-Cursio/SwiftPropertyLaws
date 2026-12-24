import Gherkin

/// The notes `--advisory` prints, read back from its text. A line it can't read is an error, so no note is overlooked.
struct AdviceNotes {
    private static var header: Regex<(Substring, Substring)> {
        /PropertyLawDiscoveryTool: (\d+) (?:advisory suggestion|round-trip pair candidate)\(s\):/
    }

    private static var roundTrip: Regex<(Substring, Substring)> {
        /\s+note: (\S+)\.\w+\(_:\) and .+ form a round-trip pair candidate\./
    }

    /// The type, what it defines and the protocol, for each missing conformance.
    private(set) var conformances: [[String]] = []
    /// Where the functions are, the property and the confidence, for each round trip.
    private(set) var roundTrips: [[String]] = []

    init(reading text: String) throws {
        var announced = 0
        var lines = text.split(separator: "\n").map(String.init)[...]
        while let line = lines.popFirst() {
            if let announcement = line.wholeMatch(of: Self.header) {
                announced += Int(announcement.1) ?? 0
            } else if let note = line.wholeMatch(of: /\s+note: (\S+) defines (.+) but does not declare (\w+)\./) {
                conformances.append([String(note.1), String(note.2), String(note.3)])
                try Self.skip(["Consider conforming", "confidence: high"], in: &lines)
            } else if let note = line.wholeMatch(of: Self.roundTrip) {
                let property = try Self.detail(/Consider writing a property that asserts (.+) for all x\./, in: &lines)
                let confidence = try Self.detail(/confidence: (\w+)/, in: &lines)
                roundTrips.append([String(note.1), property, confidence])
                try Self.skip(["evidence: "], in: &lines)
            } else {
                throw StepFailure("The advice has a line this step can't read: \(line)")
            }
        }
        try expect(
            announced == conformances.count + roundTrips.count,
            "The advice announces \(announced) notes and has \(conformances.count + roundTrips.count)."
        )
    }

    /// Drops the lines under a note that say no more than the feature's own words, one for each of `starts`.
    private static func skip(_ starts: [String], in lines: inout ArraySlice<String>) throws {
        for start in starts {
            let line = lines.popFirst()?.trimmingPrefix(while: \.isWhitespace) ?? ""
            try expect(line.hasPrefix(start), "A note has \"\(line)\" where this step expects \"\(start)\".")
        }
    }

    private static func detail(
        _ pattern: Regex<(Substring, Substring)>,
        in lines: inout ArraySlice<String>
    ) throws -> String {
        let line = lines.popFirst()?.trimmingPrefix(while: \.isWhitespace) ?? ""
        guard let match = line.wholeMatch(of: pattern) else {
            throw StepFailure("A note has a line this step can't read: \(line)")
        }
        return String(match.1)
    }
}
