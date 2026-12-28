enum InvocationError: Error, CustomStringConvertible {
    case missingFlag(String)
    case missingValue(String)
    case unknownArgument(String)
    case invalidValue(flag: String, value: String, allowed: String)

    var description: String {
        switch self {
        case .missingFlag(let flag): return "missing required flag \(flag)"
        case .missingValue(let flag): return "missing value for \(flag)"
        case .unknownArgument(let arg): return "unknown argument: \(arg)"

        case let .invalidValue(flag, value, allowed):
            return "invalid value '\(value)' for \(flag); allowed: \(allowed)"
        }
    }
}

/// Argv-parsed invocation. Plugin → tool argv shape:
/// `--target <name> --module <name> --output <path> [--advisory] [--advisory-min <level>]
///  --source-files <p1> <p2> ...`
struct ToolInvocation: Sendable {
    /// The target's name, as the package and the user write it.
    let target: String
    /// The name to `import` the target by: `my_lib` for a target `my-lib`.
    /// The target's own name if `--module` is left out.
    let moduleName: String
    let outputPath: String
    let sourceFiles: [String]
    /// Dependency sources, read for declarations only — see
    /// `ModuleScanner.scan(sourceFiles:contextFiles:)`.
    let contextFiles: [String]
    /// Modules to `import` in the generated file beyond those the scan can
    /// infer — the opt-in path for a package that *supplies* generators, such
    /// as `PropertyLawSyntax` answering the emitted `Syntax.gen()`.
    ///
    /// Not inferred: an opt-in product's import would break the build of every
    /// project that has the type and not the dependency, turning a clear
    /// "provide a `gen()`" diagnostic into "no such module".
    let extraImports: [String]
    let advisory: Bool
    let advisoryMinConfidence: SuggestionConfidence
    /// Optional path for the opt-in scaffold file (`--scaffold-out`).
    let scaffoldOutputPath: String?

    init(arguments: [String]) throws {
        var builder = Builder()
        var index = 0
        while index < arguments.count {
            index = try Self.advance(arguments: arguments, from: index, into: &builder)
        }
        try self.init(builder: builder)
    }

    private init(builder: Builder) throws {
        guard let targetValue = builder.values[.target] else {
            throw InvocationError.missingFlag("--target")
        }
        guard let outputValue = builder.values[.output] else {
            throw InvocationError.missingFlag("--output")
        }
        self.target = targetValue
        self.moduleName = builder.values[.module] ?? targetValue
        self.outputPath = outputValue
        self.sourceFiles = builder.sourceFiles
        self.contextFiles = builder.contextFiles
        self.extraImports = builder.extraImports
        self.advisory = builder.advisory
        self.advisoryMinConfidence = builder.advisoryMin
        self.scaffoldOutputPath = builder.values[.scaffoldOut]
    }

    /// Mutable accumulator for the argv loop — keeps `init(arguments:)`
    /// under the cyclomatic-complexity / function-length lints.
    private struct Builder {
        /// What follows each flag that is given once and takes any text.
        var values: [ToolFlag: String] = [:]
        var sourceFiles: [String] = []
        var contextFiles: [String] = []
        var extraImports: [String] = []
        var advisory = false
        var advisoryMin: SuggestionConfidence = .high
    }

    /// Consumes one flag (and its value, if any) from `arguments` and
    /// returns the next index. The dispatch lives here so the init
    /// itself stays a tight while loop.
    private static func advance(
        arguments: [String],
        from index: Int,
        into builder: inout Builder
    ) throws -> Int {
        let arg = arguments[index]
        guard let flag = ToolFlag(rawValue: arg) else {
            throw InvocationError.unknownArgument(arg)
        }
        switch flag {
        case .target, .module, .output, .scaffoldOut:
            builder.values[flag] = try requireValue(after: arg, arguments: arguments, at: index)
            return index + 2

        case .advisory:
            builder.advisory = true
            return index + 1

        case .advisoryMin:
            let raw = try requireValue(after: arg, arguments: arguments, at: index)
            guard let level = SuggestionConfidence(rawValue: raw) else {
                throw InvocationError.invalidValue(
                    flag: arg, value: raw, allowed: "low | medium | high"
                )
            }
            builder.advisoryMin = level
            return index + 2

        case .sourceFiles:
            return consumeSourceFiles(arguments: arguments, from: index + 1, into: &builder)

        case .contextFiles:
            return consumeContextFiles(arguments: arguments, from: index + 1, into: &builder)

        case .extraImport:
            builder.extraImports.append(
                try requireValue(after: arg, arguments: arguments, at: index)
            )
            return index + 2
        }
    }

    /// The word after `flag`. As in `consumePaths`, one that starts with `--`
    /// is the next flag.
    private static func requireValue(
        after flag: String,
        arguments: [String],
        at index: Int
    ) throws -> String {
        let next = index + 1
        guard next < arguments.count, !arguments[next].hasPrefix("--") else {
            throw InvocationError.missingValue(flag)
        }
        return arguments[next]
    }

    /// `--source-files` greedily consumes positional arguments until the
    /// next `--`-prefixed flag (or end of input).
    private static func consumeSourceFiles(
        arguments: [String],
        from start: Int,
        into builder: inout Builder
    ) -> Int {
        consumePaths(arguments: arguments, from: start) { builder.sourceFiles.append($0) }
    }

    private static func consumeContextFiles(
        arguments: [String],
        from start: Int,
        into builder: inout Builder
    ) -> Int {
        consumePaths(arguments: arguments, from: start) { builder.contextFiles.append($0) }
    }

    /// Variadic path list, terminated by the next `--flag` or end of argv.
    private static func consumePaths(
        arguments: [String],
        from start: Int,
        append: (String) -> Void
    ) -> Int {
        var index = start
        while index < arguments.count, !arguments[index].hasPrefix("--") {
            append(arguments[index])
            index += 1
        }
        return index
    }
}
