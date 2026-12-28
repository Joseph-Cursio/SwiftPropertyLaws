/// The types and typealiases of a scanned module, and what a name written in
/// one of them refers to.
struct TypeUniverse {
    let shapesByName: [String: TypeShape]

    /// Names that appeared on **more than one distinct** `TypeShape`. Lookup
    /// refuses these: see `GeneratorResolver.init(types:aliases:integers:)`.
    let ambiguousNames: Set<String>

    /// The typealiases of the scanned source, mapping the alias name to its
    /// underlying type spelling (e.g. `UserID` → `Int`).
    private let aliases: [String: String]

    init(types: [TypeShape], aliases: [String: String]) {
        var byName: [String: TypeShape] = [:]
        var ambiguous: Set<String> = []
        for shape in types {
            if let existing = byName[shape.name] {
                // Same type seen twice is not a conflict; two different types
                // sharing a bare name is.
                if existing != shape { ambiguous.insert(shape.name) }
                continue
            }
            byName[shape.name] = shape
        }
        self.shapesByName = byName
        self.ambiguousNames = ambiguous
        self.aliases = aliases
    }

    /// What one spelling refers to from one scope.
    enum Lookup {
        case shape(TypeShape)
        case alias(key: String, underlying: String)
        case failed(ResolutionFailure)
    }

    /// What `spelling`, written inside the type named `scope`, refers to.
    ///
    /// **This is Swift's unqualified lookup, innermost scope first**: inside
    /// `A.B` the spelling `X` means `A.B.X`, else `A.X`, else a top-level `X`.
    /// `scope == nil` is module scope. A dotted spelling walks the same chain,
    /// so `Inner.Kind` written inside `Outer` reaches `Outer.Inner.Kind`.
    ///
    /// **It replaced a leaf index**, which answered a bare `Counted` with the
    /// one scanned type whose last component was `Counted`, wherever that type
    /// was nested. The index existed for the lexical case — `let x: Counted`
    /// inside `BitSet` means `BitSet.Counted`, which a flat universe cannot
    /// otherwise model — but it could not tell that case from a bare name
    /// meaning a type in **a module the scan does not contain**. SwiftAssist's
    /// `SymbolSummary.init(from symbol: Symbol)` takes SwiftSourceKitClient's
    /// `Symbol`; the only scanned `Symbol` was `XcodeDocument.Symbol`, nested in
    /// an unrelated type, so the resolver built one of those and the emitted
    /// call did not compile (SwiftPropertyLaws#63). The ambiguity rule could
    /// not catch it: the imported type is never scanned, so the universe saw
    /// one candidate. A name the scope chain does not reach is now
    /// `.notInUniverse`, which is what it is.
    ///
    /// Two further defects went with the index. **A top-level namesake used to
    /// shadow a nested type inside its own parent** — the index was consulted
    /// only after the full-name map missed, so `let c: Counted` inside `BitSet`
    /// built the top-level `Counted` whenever one existed, though Swift reads it
    /// as `BitSet.Counted`. And **a self-referential nested type reached through
    /// its leaf overflowed the stack**: the cycle guard compared the spelling
    /// `Node` against the in-progress `Outer.Node`, never matched, and derived
    /// again forever. Keying the guard on the name found closes that.
    ///
    /// Ambiguity is checked at each scope before moving outward, so a
    /// collision at an inner scope is reported rather than skipped over — Swift
    /// would stop there too.
    func lookup(_ spelling: String, from scope: String?) -> Lookup {
        var enclosing = scope.map { $0.split(separator: ".").map(String.init) } ?? []
        while true {
            let candidate = (enclosing + [spelling]).joined(separator: ".")
            if ambiguousNames.contains(candidate) { return .failed(.ambiguous) }
            if let underlying = aliases[candidate] { return .alias(key: candidate, underlying: underlying) }
            if let shape = shapesByName[candidate] { return .shape(shape) }
            guard !enclosing.isEmpty else { return .failed(.notInUniverse) }
            enclosing.removeLast()
        }
    }
}
