/// Works out the `import` lines of a generated file, so that every name in it
/// means one thing.
///
/// **A dependency's type is imported by itself,** as in `import struct
/// Shop.Price`. `import Shop` brings in all of Shop's public names, and
/// `import Testing` and `import PropertyLawKit` bring in theirs. A `Tag` or a
/// `Comment` of Shop's was then "ambiguous for type lookup", and so was every
/// type of the target that Shop has the name of. A name that is imported by
/// itself wins over the others.
struct ImportPlan: Sendable, Equatable {
    /// The target's own top-level names, without the private ones.
    var ownNames: Set<String> = []
    /// The top-level names that each dependency makes public.
    var publicNames: [String: Set<String>] = [:]
    /// The modules that each module passes on with `@_exported import`.
    var exports: [String: Set<String>] = [:]
    /// The names that each module passes on one by one, as in `@_exported import
    /// struct Shop.Price`, each with its modules. `nil` is the target.
    var exportedNames: [String?: [String: Set<String>]] = [:]
    /// The modules that the target passes on, and `@testable import` with it.
    var exportedByTarget: Set<String> = []

    /// Names that generated code uses for something else.
    static let usedInTests = usedInGenerators.union(["Suite", "Test"])

    /// The ones that are types. A dependency's `Character` that is imported by
    /// itself would take the place of Swift's in every generator of the file.
    static let usedInGenerators: Set<String> = [
        "Gen", "Generator", "Array", "Bool", "Character", "Data", "Date", "Decimal",
        "Dictionary", "Double", "Float", "Int", "Optional", "Set", "String", "URL", "UUID",
    ]

    /// What to write after the word `import`, sorted by module. Each of
    /// `imports` is a module, or a type such as `struct Shop.Tag`.
    ///
    /// A whole module is there for what it adds to another module's type. The
    /// test mostly compiles without it, and not at all if the module has the
    /// name of a type in the target. So then it is left out, unless it is one
    /// of `required`.
    func lines(for imports: Set<String>, required: Set<String>) -> [String] {
        imports
            .filter { $0.contains(" ") || required.contains($0) || !clashes($0) }
            .union(required)
            .sorted { (Self.path(of: $0), $0) < (Self.path(of: $1), $1) }
    }

    /// `Shop` in both `Shop` and `struct Shop.Tag`.
    static func module(of line: String) -> String {
        String(path(of: line).prefix { $0 != "." })
    }

    /// `modules` and everything that they pass on.
    func closure(of modules: Set<String>) -> Set<String> {
        var found: Set<String> = []
        var next = modules
        while !next.isEmpty {
            found.formUnion(next)
            next = Set(next.flatMap { exports[$0] ?? [] }).subtracting(found)
        }
        return found
    }

    /// The same for each module by itself.
    var closures: [String: Set<String>] { exports.mapValues(closure(of:)) }

    private static func path(of line: String) -> String {
        line.split(separator: " ").last.map(String.init) ?? line
    }

    private func clashes(_ module: String) -> Bool {
        let taken = ownNames.union(Self.usedInTests)
        return closure(of: [module]).contains { !taken.isDisjoint(with: publicNames[$0] ?? []) }
    }
}
