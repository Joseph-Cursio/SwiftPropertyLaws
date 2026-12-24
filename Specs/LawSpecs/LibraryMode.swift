import Gherkin

/// How a scenario compares a value with its decoded copy.
enum LibraryMode: Equatable {
    case strict
    case semantic
    case partial([String])

    /// Reads a mode as the code writes it: `.strict`, `.semantic(equivalent: isSame)` or `.partial(fields: [\.id])`.
    init(_ code: String) throws {
        let (prefix, suffix) = (".partial(fields: [", "])")
        switch code {
        case ".strict":
            self = .strict

        case ".semantic(equivalent: isSame)":
            self = .semantic

        case _ where code.hasPrefix(prefix) && code.hasSuffix(suffix):
            let keyPaths = code.dropFirst(prefix.count).dropLast(suffix.count)
            self = .partial(try keyPaths.isEmpty ? [] : keyPaths.split(separator: ", ").map { keyPath in
                try expect(keyPath.hasPrefix(#"\."#), "\(keyPath) isn't a key path, such as \\.name.")
                return String(keyPath.dropFirst(2))
            })

        default:
            throw StepFailure("""
                There is no mode \(code): write .strict, .semantic(equivalent: isSame) or .partial(fields: [\\.name]).
                """)
        }
    }
}
