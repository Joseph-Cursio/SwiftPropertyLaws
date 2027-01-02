/// The types and typealiases of a scanned module and of its dependencies, and
/// what a name written in one of them refers to.
struct TypeUniverse {
    /// The scanned module's own types.
    private let ownShapes: [String: TypeShape]

    /// Names that appeared on **more than one distinct** `TypeShape` of the
    /// scanned module. Lookup refuses these: see
    /// `GeneratorResolver.init(types:aliases:integers:)`.
    let ambiguousNames: Set<String>

    /// The dependencies' types. Two of them may have types of one name.
    private let foreignShapes: [String: [TypeShape]]

    /// The typealiases of the scanned source, such as `UserID` for `Int`.
    private let ownAliases: [String: ScannedAlias]
    private let foreignAliases: [String: [ScannedAlias]]

    /// Top-level names that mean something else in the generated file than in
    /// the dependency that declares them, so nothing there can name its type.
    private let takenNames: Set<String>

    /// The scanned module's own name, if the caller knows it.
    private let module: String?

    /// The modules that each module passes on, so that `Shop.Price` can be a
    /// type of `ShopCore`.
    private let exports: [String: Set<String>]

    init(
        types: [TypeShape],
        aliases: [ScannedAlias],
        takenNames: Set<String> = [],
        module: String? = nil,
        exports: [String: Set<String>] = [:]
    ) {
        var byName: [String: TypeShape] = [:]
        var ambiguous: Set<String> = []
        for shape in types where !shape.home.isForeign {
            if let existing = byName[shape.name] {
                // Same type seen twice is not a conflict; two different types
                // sharing a bare name is.
                if existing != shape { ambiguous.insert(shape.name) }
                continue
            }
            byName[shape.name] = shape
        }
        ownShapes = byName
        ambiguousNames = ambiguous
        foreignShapes = Dictionary(grouping: types.filter(\.home.isForeign), by: \.name)
        ownAliases = Dictionary(aliases.filter { !$0.home.isForeign }.map { ($0.name, $0) }) { _, last in last }
        foreignAliases = Dictionary(grouping: aliases.filter(\.home.isForeign), by: \.name)
        self.takenNames = takenNames
        self.module = module
        self.exports = exports
    }

    /// Where a name is written: inside the type `name`, or at module scope if
    /// that is `nil`, in a file of `home`.
    struct Scope {
        var name: String?
        var home = TypeHome.target
    }

    /// What one spelling refers to from one scope.
    enum Lookup {
        case shape(TypeShape)
        case alias(ScannedAlias)
        case failed(ResolutionFailure)
    }

    /// The scope inside the type that `name` means at module scope.
    func scope(inside name: String) -> Scope {
        guard case .shape(let shape) = lookup(name, from: Scope()) else { return Scope(name: name) }
        return Scope(name: shape.name, home: shape.home)
    }

    /// The type of that name which `module` declares, or the target if it is `nil`.
    func shape(named name: String, in module: String?) -> TypeShape? {
        let foreign = foreignShapes[name]?.first { $0.home.module == module }
        return module == nil ? ownShapes[name] ?? foreign : foreign
    }

    /// The modules to import before `shape` can be named, each as what follows
    /// the word `import`: `struct Shop.Price`, or `Shop` where only the whole
    /// module will do.
    ///
    /// The one that declares it, and the one that declares the type around it
    /// all: in `extension Cart { struct Line }` that may be another module.
    func imports(toName shape: TypeShape) -> Set<String> {
        guard shape.home.isForeign || shape.name.contains(".") else { return [] }
        let outermost = Self.outermost(shape.name)
        let container = shape.name == outermost ? shape : type(outermost, seenFrom: shape.home)
        var imports: Set<String> = []
        if let container, container.home.isForeign, let itsModule = container.home.module {
            // `import actor` doesn't exist.
            let kind = container.kind == .actor ? "class" : container.kind.rawValue
            imports.insert("\(kind) \(itsModule).\(outermost)")
        }
        if let itsModule = shape.home.module, container?.home.isSameModule(as: shape.home) != true {
            imports.insert(itsModule)
        }
        if let generatorModule = shape.generatorModule { imports.insert(generatorModule) }
        return imports
    }

    /// Also one whose name is taken: an import is needed all the same.
    private func type(_ name: String, seenFrom home: TypeHome) -> TypeShape? {
        let found = declarations(of: name, seenFrom: home)
        guard found.count == 1, case .shape(let shape) = found[0] else { return nil }
        return shape
    }

    private static func outermost(_ name: String) -> String {
        String(name.prefix { $0 != "." })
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
    ///
    /// **At each scope the file's own module comes first, then the modules it
    /// can see** (issue #149). What a file doesn't import it doesn't mean: a
    /// `Measurement` beside `import Foundation` is Foundation's, also when some
    /// dependency has one. Two visible modules with the name are ambiguous,
    /// unless one of them comes first (`TypeHome.meant`). And a name in a
    /// dependency never reaches a type of the target.
    ///
    /// Last comes `Shop.Price` with the module in front. Swift, too, looks for a
    /// type called `Shop` before it.
    func lookup(_ spelling: String, from scope: Scope) -> Lookup {
        // Inside the type, `Self.Kind` and `Kind` are one.
        if spelling.hasPrefix("Self.") { return lookup(String(spelling.dropFirst("Self.".count)), from: scope) }
        var enclosing = scope.name.map { $0.split(separator: ".").map(String.init) } ?? []
        while true {
            let candidate = (enclosing + [spelling]).joined(separator: ".")
            let found = declarations(of: candidate, seenFrom: scope.home)
            if !found.isEmpty { return result(found) }
            guard !enclosing.isEmpty else { break }
            enclosing.removeLast()
        }
        return result(declarations(ofQualified: spelling, seenFrom: scope.home))
    }

    private func result(_ found: [Declaration]) -> Lookup {
        guard let first = found.first else { return .failed(.notInUniverse) }
        guard found.count == 1 || areOneType(found) else { return .failed(.ambiguous) }
        switch first {
        case .alias(let alias):
            return .alias(alias)

        case .shape(let shape):
            if !shape.home.isForeign, ambiguousNames.contains(shape.name) { return .failed(.ambiguous) }
            return whyNoTestCanName(shape).map { .failed(.noStrategy(reason: $0)) } ?? .shape(shape)
        }
    }

    enum Declaration: ScannedDeclaration {
        case shape(TypeShape)
        case alias(ScannedAlias)

        var home: TypeHome {
            switch self {
            case .shape(let shape): return shape.home
            case .alias(let alias): return alias.home
            }
        }

        var accessLevel: AccessLevel {
            switch self {
            case .shape(let shape): return shape.accessLevel
            case .alias(let alias): return alias.accessLevel
            }
        }
    }

    /// What `name`, spelled out in full, can mean in a file of `home`.
    private func declarations(of name: String, seenFrom home: TypeHome) -> [Declaration] {
        let own = ownDeclarations(of: name, seenFrom: home)
        let foreign = (foreignShapes[name] ?? []).map(Declaration.shape)
            + (foreignAliases[name] ?? []).map(Declaration.alias)
        let visible = home.meant(by: name, among: foreign.filter { $0.isPublic && !$0.home.isSameModule(as: home) })
        let container = ownDeclarations(of: Self.outermost(name), seenFrom: home).first
        // A private type of the target is for its own file, and no generator
        // can use it. Elsewhere the name means the dependency's.
        if !home.isForeign, !visible.isEmpty, container?.isHidden ?? true { return visible }
        switch container {
        // In a type `Message` of its own, `Kind` isn't another `Message`'s.
        case .shape(let shape) where shape.hasPrimaryDeclaration:
            return own

        // With `typealias Cart = Market.Cart`, `Cart.Line` is Market's.
        case .alias(let alias) where alias.name != name && own.isEmpty:
            let path = alias.underlying + name.dropFirst(alias.name.count)
            return declarations(ofQualified: path, seenFrom: alias.home)

        // `extension Color` may be of SwiftUI's, which the scan hasn't read. It
        // declares nothing, so it doesn't hide another `Color`.
        default:
            return visible.isEmpty || declares(own) ? own : visible
        }
    }

    private func declares(_ declarations: [Declaration]) -> Bool {
        declarations.contains { declaration in
            guard case .shape(let shape) = declaration else { return true }
            return shape.hasPrimaryDeclaration
        }
    }

    private func ownDeclarations(of name: String, seenFrom home: TypeHome) -> [Declaration] {
        guard home.isForeign else {
            if let alias = ownAliases[name] { return [.alias(alias)] }
            return ownShapes[name].map { [.shape($0)] } ?? []
        }
        return (foreignShapes[name] ?? []).filter { $0.home.isSameModule(as: home) }.map(Declaration.shape)
            + (foreignAliases[name] ?? []).filter { $0.home.isSameModule(as: home) }.map(Declaration.alias)
    }

    /// What `Shop.Price` means where `Shop` is no type but a module.
    private func declarations(ofQualified spelling: String, seenFrom home: TypeHome) -> [Declaration] {
        let qualifier = Self.outermost(spelling)
        let name = String(spelling.dropFirst(qualifier.count + 1))
        guard !name.isEmpty else { return [] }
        if !home.isForeign, qualifier == module { return ownDeclarations(of: name, seenFrom: home) }
        let all = (foreignShapes[name] ?? []).map(Declaration.shape)
            + (foreignAliases[name] ?? []).map(Declaration.alias)
        let passedOn = exports[qualifier] ?? []
        let usable = all.filter { found in
            guard let itsModule = found.home.module else { return false }
            guard itsModule != qualifier || home.module != qualifier else { return true }
            return (itsModule == qualifier || passedOn.contains(itsModule))
                && found.isPublic && home.reaches(found.home)
        }
        return usable.preferring { $0.home.module == qualifier }
    }

    /// Whether `shape` is called `Shop.Price`, where `Shop` is the module.
    private func namesItsModule(_ shape: TypeShape) -> Bool {
        let outermost = Self.outermost(shape.name)
        guard let itsModule = shape.home.module, outermost != shape.name,
              itsModule == outermost || exports[outermost]?.contains(itsModule) == true else { return false }
        return foreignShapes[outermost]?.contains { $0.home.module == itsModule } != true
    }

    /// Why the generated file can't write a dependency's type, or `nil` if it can.
    private func whyNoTestCanName(_ shape: TypeShape) -> String? {
        guard shape.home.isForeign else { return nil }
        let place = shape.home.module.map { " in `\($0)`" } ?? " in a dependency"
        guard shape.isPublic else { return "`\(shape.name)` isn't public\(place)." }
        let outermost = Self.outermost(shape.name)
        // An extension of `Shop.Price` is called that where the target has a
        // `Price` too. With both modules imported whole, `Price` means neither.
        guard takenNames.contains(outermost) || namesItsModule(shape) else { return nil }
        return "`\(outermost)` is declared\(place), and the test would mean another type by that name."
    }
}
