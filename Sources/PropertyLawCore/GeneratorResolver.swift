/// Tier 3 — resolves nested custom-type generators across a whole-module
/// type universe. Derivation can't see sibling types from a single
/// `TypeShape` in isolation, so the discovery plugin (which scans the whole
/// module) builds a `GeneratorResolver` from every `TypeShape` it found and
/// passes `customTypeGenerator(forTypeName:)` as the `resolve` closure to
/// `DerivationStrategist.strategy(for:resolve:)`.
///
/// When a member or init parameter is a custom type, the resolver:
/// - references `Type.gen()` if the type supplies a user generator;
/// - otherwise recursively derives the type's own strategy and *inlines* its
///   generator expression (so the generated test is self-contained — no
///   generated `gen()` methods required);
/// - calls a function for a type that contains itself, also through other
///   types. `supportingDeclarations` has those functions;
/// - returns `nil` for external types (not in the universe) and for a type
///   that always calls itself again, with no list, set or optional to end it.
///   Both keep the referencing type at `.todo`.
///
/// The macro path doesn't use this — it only sees one type, so nested custom
/// members stay `.todo` there (the `resolve` default).
///
/// A reference type so it can memoize across the whole scan. Without the memo,
/// deeply nested universes (e.g. swift-syntax) re-resolve shared subtrees
/// exponentially. **An answer is kept only when it means the same to everyone
/// who asks.** Halfway through a cycle it doesn't: it holds a call that makes
/// sense only inside the function of a type further up. So the types that lead
/// back to each other stay open until the last of them is done, and get their
/// answers together (`OpenTypes`, `RecursiveGroup`).
public final class GeneratorResolver {
    let universe: TypeUniverse

    /// How large the integers may be in a type named at module scope.
    private let integers: IntegerRange

    var memo: [GeneratorTarget: DerivationStrategist.ComposedGenerator?] = [:]

    /// One type's own generator, not yet known to stand by itself.
    struct Body {
        let expression: String
        let imports: Set<String>
        let calls: [GeneratorTarget]
    }

    var open = OpenTypes<GeneratorTarget, Body>()

    /// How many of its initializers a type has to do without, from the first,
    /// because they lead back to it without end.
    var skippedInitializers: [GeneratorTarget: Int] = [:]

    /// Why each type or alias that was found and derived to `nil` did so. How
    /// large an integer may be doesn't decide whether a type derives, so it isn't
    /// part of the key. A spelling that found nothing needs no entry: `lookup`
    /// says why again.
    var failures: [Found: ResolutionFailure] = [:]

    struct Found: Hashable {
        let name: String
        let module: String?
    }

    /// Helper `func`s built during resolution.
    ///
    /// Recursive generators cannot be inlined, and the plan tree that carries
    /// their declaration does **not** survive the strategy layer —
    /// `MemberSpec.generatorExpression` is a `String`, so a nested recursive
    /// type's declaration is flattened away the moment it becomes a member.
    /// Accumulating here instead means the caller can ask the resolver what it
    /// built, whatever depth it was built at.
    var recursiveDeclarations: [GeneratorTarget: RecursiveHelper] = [:]

    /// Every recursive helper this resolver emitted, sorted for stable output.
    /// A caller writing a stub must emit these **above** the check that calls them.
    public var supportingDeclarations: [String] {
        recursiveHelpers.map(\.declaration)
    }

    /// `supportingDeclarations` with the name of each, in the same order.
    package var recursiveHelpers: [RecursiveHelper] {
        recursiveDeclarations
            .sorted { lhs, rhs in
                if lhs.key.name != rhs.key.name { return lhs.key.name < rhs.key.name }
                if lhs.key.module != rhs.key.module { return (lhs.key.module ?? "") < (rhs.key.module ?? "") }
                return lhs.key.integers != .bounded && rhs.key.integers == .bounded
            }
            .map(\.value)
    }

    /// The names of self-referential types that two modules have. Their functions
    /// would be called the same. Of a nested one it is the name around it all.
    package var recursiveNamesOfSeveralTypes: Set<String> {
        let modules = Dictionary(grouping: recursiveDeclarations.keys, by: \.name).filter { _, targets in
            Set(targets.map(\.module)).count > 1
        }
        return Set(modules.keys.map { String($0.prefix { $0 != "." }) })
    }

    /// Whether `typeName` resolved to a depth-budgeted recursive helper, so a
    /// caller can use the helper call directly as that type's generator rather
    /// than re-composing it memberwise.
    public func isRecursive(_ typeName: String) -> Bool {
        recursiveDeclarations.keys.contains { $0.name == typeName }
    }

    /// Build a resolver over a module's type universe.
    ///
    /// **An ambiguous name resolves to nothing, deliberately.** `TypeShape.name`
    /// is a single unqualified string, so a scanner that records nested types
    /// (`Foo.Kind`, `Bar.Kind`) under their bare names hands this initializer
    /// several distinct shapes all called `Kind`. This used to be
    /// `uniquingKeysWith: { first, _ in first }`: the universe silently kept
    /// whichever arrived first, and a member typed `Kind` on `Foo` could be
    /// generated from `Bar`'s nested enum — a generator for **the wrong type**,
    /// emitted with no diagnostic anywhere.
    ///
    /// The two ways to be wrong here are not symmetric, which is what settles
    /// it. Guess, and you emit a plausible expression built from an unrelated
    /// type: it compiles when the shapes happen to be compatible, and the
    /// property then runs against values it was never about. Refuse, and the
    /// referencing type stays `.todo` — a visible boundary the caller can
    /// close by supplying a qualified name.
    ///
    /// So: a name carried by two or more *distinct* shapes is recorded as
    /// ambiguous and resolves to `nil`. Duplicates of the *same* shape (the
    /// same type reached twice while scanning) are not ambiguity and collapse
    /// as before.
    ///
    /// Callers that scan nested types should record and reference them by
    /// qualified name (`Foo.Kind`). Qualified spellings need no support here —
    /// every emitter interpolates `typeName` verbatim, so `Foo.Kind(…)` and
    /// `Gen.element(of: Foo.Kind.allCases)` already come out right. A bare
    /// spelling *inside* a scanned type reaches its nested namesakes through
    /// that type's scope; see `TypeUniverse.lookup(_:from:)`.
    ///
    /// Found by SwiftInferProperties' self-dogfood road test, where **eight**
    /// distinct types named `Kind` collapsed to one — and the survivor was an
    /// unrelated CLI-internal enum.
    ///
    /// - Parameter integers: how large the integers may be. Pass the same value
    ///   to `DerivationStrategist.strategy(for:resolve:emissionSite:integers:)`.
    public init(types: [TypeShape], aliases: [String: String] = [:], integers: IntegerRange = .full) {
        self.universe = TypeUniverse(
            types: types,
            aliases: aliases.map { ScannedAlias(name: $0.key, underlying: $0.value) }
        )
        self.integers = integers
    }

    /// A resolver over the types of a module and its dependencies.
    ///
    /// - Parameter takenNames: top-level names that a test can't use for a
    ///   dependency's type, because they mean something else there.
    /// - Parameter module: the scanned module's own name.
    /// - Parameter exports: the modules that each module passes on.
    package init(
        types: [TypeShape],
        aliases: [ScannedAlias],
        takenNames: Set<String>,
        integers: IntegerRange,
        module: String? = nil,
        exports: [String: Set<String>] = [:]
    ) {
        self.universe = TypeUniverse(
            types: types, aliases: aliases, takenNames: takenNames, module: module, exports: exports
        )
        self.integers = integers
    }

    /// The modules to import before `shape` can be named, each as what follows
    /// the word `import`, such as `struct Shop.Price`.
    package func imports(toName shape: TypeShape) -> Set<String> {
        universe.imports(toName: shape)
    }

    /// The bare names this resolver refuses because the universe carried more
    /// than one distinct type under each. Exposed so a scanner can report the
    /// collisions rather than wonder why a type stayed `.todo`.
    public var ambiguousTypeNames: Set<String> { universe.ambiguousNames }

    /// Why `typeName` has no generator, or `nil` when it has one.
    ///
    /// Resolves the name first if nothing has asked yet, so the answer does not
    /// depend on what the caller happened to derive beforehand. The name is
    /// read at module scope, as `customTypeGenerator(forTypeName:)` reads it.
    public func resolutionFailure(forTypeName typeName: String) -> ResolutionFailure? {
        failure(for: typeName, from: TypeUniverse.Scope())
    }

    /// Why `typeName`, written inside the type named `scope`, has no generator.
    ///
    /// The overload a `.noStrategy` reason needs: `Outer`'s reason names its
    /// member as written — `` `inner: Inner` resolves to no generator `` — and
    /// a bare `Inner` asked about at module scope is `.notInUniverse`, which is
    /// true there and says nothing about why `Outer.Inner` failed. Ask from
    /// `Outer` and the answer is `Outer.Inner`'s own.
    public func resolutionFailure(forTypeName typeName: String, within scope: String) -> ResolutionFailure? {
        failure(for: typeName, from: universe.scope(inside: scope))
    }

    private func failure(for spelling: String, from scope: TypeUniverse.Scope) -> ResolutionFailure? {
        guard resolve(spelling, from: scope, integers: integers) == nil else { return nil }
        switch universe.lookup(spelling, from: scope) {
        case .failed(let failure): return failure
        case .alias(let alias): return failures[Found(name: alias.name, module: alias.home.module)]
        case .shape(let shape): return failures[Found(name: shape.name, module: shape.home.module)]
        }
    }

    /// Resolve closure for `DerivationStrategist.strategy(for:resolve:)` and
    /// `composedGenerator(forTypeName:resolve:)`: maps a custom-type spelling
    /// to its generator, recursing through the universe.
    ///
    /// The spelling is read **at module scope**, which is where the generated
    /// code that uses the answer is written: `BitSet.Counted` resolves, a bare
    /// `Counted` does not. To resolve a shape's *members*, pass
    /// `resolve(within: shape.name)` instead — they were written inside it.
    public func customTypeGenerator(
        forTypeName name: String
    ) -> DerivationStrategist.ComposedGenerator? {
        resolve(name, from: TypeUniverse.Scope(), integers: integers)
    }

    /// The resolve closure for spellings written **inside** the type named
    /// `scope`: a member or initializer parameter of that type, or anything in
    /// a function declared on it. Lookup starts at `scope` and works outward,
    /// so `Counted` written inside `BitSet` reaches `BitSet.Counted`.
    ///
    /// **This is the closure for `DerivationStrategist.strategy(for: shape,
    /// resolve:)`.** Passing `customTypeGenerator` there reads the shape's
    /// members at module scope, where a bare nested name means nothing; that
    /// went unnoticed while a leaf index guessed on every miss, and the guess
    /// is what SwiftPropertyLaws#63 removed.
    ///
    /// Not an overload of `customTypeGenerator`, deliberately: callers take that
    /// one unapplied (`let resolve = resolver.customTypeGenerator`), and a
    /// second overload would make every such reference ambiguous.
    ///
    /// The types it finds are parts of `scope`, so their integers are bounded
    /// when `scope` is a type that adds and this resolver bounds those.
    public func resolve(within scope: String) -> DerivationStrategist.CustomTypeResolver {
        let found = universe.scope(inside: scope)
        var range = integers
        if case .shape(let shape) = universe.lookup(scope, from: TypeUniverse.Scope()) {
            range = integers.inside(shape)
        }
        return { name in self.resolve(name, from: found, integers: range) }
    }

    /// The same for a type that the scan found. Two dependencies may have types
    /// of one name, so the name alone doesn't say which.
    package func resolve(within shape: TypeShape) -> DerivationStrategist.CustomTypeResolver {
        let range = integers.inside(shape)
        return { name in self.resolve(name, from: Self.scope(inside: shape), integers: range) }
    }

    static func scope(inside shape: TypeShape) -> TypeUniverse.Scope {
        TypeUniverse.Scope(name: shape.name, home: shape.home)
    }

    private func resolve(
        _ spelling: String,
        from scope: TypeUniverse.Scope,
        integers: IntegerRange,
        following aliasNames: Set<Found> = []
    ) -> DerivationStrategist.ComposedGenerator? {
        switch universe.lookup(spelling, from: scope) {
        case .failed:
            return nil

        case .alias(let alias):
            let key = Found(name: alias.name, module: alias.home.module)
            // An alias is never where a type repeats: in `typealias Kids =
            // [Node]` that is `Node`. And its answer isn't kept: inside `Node` it
            // holds a call that means nothing outside `Node`'s helper.
            guard !aliasNames.contains(key) else { return nil }
            // Its underlying spelling is read where the alias was declared:
            // `Account.ID = Handle` means what `Handle` means inside `Account`.
            let around = alias.name.split(separator: ".").dropLast().joined(separator: ".")
            let declaringScope = TypeUniverse.Scope(name: around.isEmpty ? nil : around, home: alias.home)
            let result = DerivationStrategist.composedGenerator(
                forTypeName: alias.underlying,
                integers: integers
            ) { inner in
                self.resolve(
                    inner,
                    from: declaringScope,
                    integers: integers,
                    following: aliasNames.union([key])
                )
            }
            if result == nil { failures[key] = .aliasUnresolved(underlying: alias.underlying) }
            return result

        case .shape(let shape) where shape.isGeneric:
            failures[Found(name: shape.name, module: shape.home.module)] = .noStrategy(
                reason: "`\(shape.name)` is generic, and `\(spelling)` doesn't say what its parameters are."
            )
            return nil

        case .shape(let shape):
            let range = integers.inside(shape)
            return generator(
                for: shape,
                as: GeneratorTarget(name: shape.name, integers: range, module: shape.home.module)
            )
        }
    }

    private func generator(
        for shape: TypeShape,
        as target: GeneratorTarget
    ) -> DerivationStrategist.ComposedGenerator? {
        if let known = memo[target] { return known }
        if open.contains(target) { return call(to: target) }
        if shape.hasUserGen {
            return DerivationStrategist.ComposedGenerator(
                expression: "\(shape.name).gen()",
                requiredImports: imports(toName: shape)
            )
        }
        // Again when drawing from the group would never end: `shape` may be made
        // in another way. Each round rules out a type or an initializer for good.
        while true {
            open.start(target)
            guard let body = body(of: shape, as: target) else {
                // What was started since may have left an initializer for one that
                // needs this type.
                for forgotten in open.fail() { skippedInitializers[forgotten] = nil }
                memo[target] = .some(nil)
                return nil
            }
            guard let group = open.finish(with: body, calling: body.calls) else {
                return call(to: target)
            }
            settle(group, integers: target.integers)
            open.close(from: target)
            if let known = memo[target] { return known }
        }
    }

    /// A call to the function of a type whose group isn't complete yet. It is
    /// only valid inside another function of that group, so it isn't kept.
    func call(to target: GeneratorTarget) -> DerivationStrategist.ComposedGenerator {
        open.ask(for: target)
        return DerivationStrategist.ComposedGenerator(
            plan: .selfReference(typeName: target.name, helperName: target.helperName)
        )
    }

    /// `shape`'s own generator, or nil and a reason in `failures`.
    func body(of shape: TypeShape, as target: GeneratorTarget) -> Body? {
        // Every spelling in the shape was written inside it, so it is read from
        // the shape's own scope outward.
        var shape = shape
        shape.skippedInitializers = skippedInitializers[target] ?? 0
        let strategy = DerivationStrategist.strategy(
            for: shape,
            resolve: { self.resolve($0, from: Self.scope(inside: shape), integers: target.integers) },
            integers: target.integers
        )
        if case .todo(let reason) = strategy {
            failures[Found(name: shape.name, module: shape.home.module)] = .noStrategy(reason: reason)
            return nil
        }
        let expression = GeneratorExpressionEmitter.expression(typeName: shape.name, strategy: strategy)
        let functions = RecursiveGeneratorEmitter.recursionPoints(in: expression)
        return Body(
            expression: expression,
            imports: strategy.requiredImports.union(imports(toName: shape)),
            calls: open.asked.filter { functions.contains($0.helperName) }
        )
    }
}
