import PropertyLawSyntaxSupport

/// Tells whether a scanned type is generic, or inside a generic type, so that a
/// check can't name it: in `for: Tagged.self` Swift can't tell what the
/// parameter is, and the whole test target doesn't build (issue #123).
///
/// The parameters stand only on the declaration, which can be in another file
/// than the extension that declares the conformance.
///
/// **It answers only when it is sure**, like `EquatableSources`. A name that no
/// declaration explains keeps its checks.
struct GenericTypes {
    private typealias Declaration = ConformanceClauses.Declaration

    private let declarations: [String: [Declaration]]
    private let concreteGenerators: Set<String>
    private let modules: Set<String>

    /// `modules` are the names that can stand in front of a type's.
    init(_ clauses: ConformanceClauses, modules: Set<String>) {
        declarations = Dictionary(grouping: clauses.declarations, by: \.name)
        self.modules = modules.union(["Swift", "_Concurrency", "_StringProcessing", "Combine", "Foundation"])
        concreteGenerators = clauses.concreteGenerators
    }

    /// The part of `typeName` whose parameters nothing fixes, such as `Basket`
    /// for `Basket.Label`, and `nil` if a check can name the type.
    func openPart(of typeName: String) -> String? {
        let written = Self.parts(of: typeName)
        let sameTypes = (declarations[written.map(\.name).joined(separator: ".")] ?? []).flatMap(\.sameTypes)
        let parts = withoutModule(written)
        var path = ""
        for part in parts {
            path += (path.isEmpty ? "" : ".") + part.name
            // `Basket<Int>` and `[Int]` say what the parameter is.
            guard !part.isConcrete, let open = parameters(of: path) else { continue }
            let isFixed = open.isEmpty ? !sameTypes.isEmpty : GenericParameters.areFixed(open, by: sameTypes)
            if !isFixed { return path }
        }
        return nil
    }

    /// Whether the type is generic and has a `gen()` that says what its
    /// parameters are. A check can name such a type, with no generator but that.
    func hasConcreteGenerator(_ typeName: String) -> Bool {
        let name = Self.parts(of: typeName).map(\.name).joined(separator: ".")
        guard openPart(of: typeName) == name else { return false }
        // `extension Demo.Box where Item == Int` may hold it.
        return concreteGenerators.contains(name) || modules.contains { concreteGenerators.contains("\($0).\(name)") }
    }

    /// The parameters of the generic type `path`, empty if it isn't known which
    /// they are. `nil` if it isn't generic or that isn't sure: two declarations
    /// of one name, in two modules or under `#if`, can differ.
    private func parameters(of path: String) -> [String]? {
        let all = declarations[path] ?? []
        let own = all.filter { $0.place.origin == .target }
        let found = own.isEmpty ? all.filter(\.isPublic) : own
        guard !found.isEmpty else { return GenericParameters.ofKnownTypes[path] }
        return found.contains(where: \.genericParameters.isEmpty) ? nil : found.first?.genericParameters
    }

    private func withoutModule(_ parts: [Part]) -> [Part] {
        guard parts.count > 1, let first = parts.first, modules.contains(first.name),
              declarations[first.name] == nil else { return parts }
        return Array(parts.dropFirst())
    }

    private struct Part {
        /// Without backticks and type arguments.
        let name: String
        let isConcrete: Bool
    }

    /// `Basket<Shop.Gift>` and `Label` for `Basket<Shop.Gift>.Label`.
    private static func parts(of name: String) -> [Part] {
        var texts = [""]
        var depth = 0
        for character in name where character != "`" {
            if "<[(".contains(character) { depth += 1 }
            if ">])".contains(character) { depth -= 1 }
            if character == ".", depth == 0 { texts.append("") } else { texts[texts.count - 1].append(character) }
        }
        return texts.map { text in
            let bare = String(text.prefix { !"<[?".contains($0) })
            return Part(name: bare, isConcrete: bare != text)
        }
    }
}
