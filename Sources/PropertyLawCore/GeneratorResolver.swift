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
    private let universe: TypeUniverse

    /// How large the integers may be in a type named at module scope.
    private let integers: IntegerRange

    private var memo: [GeneratorTarget: DerivationStrategist.ComposedGenerator?] = [:]

    /// One type's own generator, not yet known to stand by itself.
    private struct Body {
        let expression: String
        let imports: Set<String>
        let calls: [GeneratorTarget]
    }

    private var open = OpenTypes<GeneratorTarget, Body>()

    /// How many of its initializers a type has to do without, from the first,
    /// because they lead back to it without end.
    private var skippedInitializers: [GeneratorTarget: Int] = [:]

    /// Why each found name that derived to `nil` did so. By name alone: how
    /// large an integer may be doesn't decide whether a type derives.
    /// A spelling that found nothing needs no entry: `lookup` says why again.
    private var failures: [String: ResolutionFailure] = [:]

    /// Helper `func`s built during resolution.
    ///
    /// Recursive generators cannot be inlined, and the plan tree that carries
    /// their declaration does **not** survive the strategy layer —
    /// `MemberSpec.generatorExpression` is a `String`, so a nested recursive
    /// type's declaration is flattened away the moment it becomes a member.
    /// Accumulating here instead means the caller can ask the resolver what it
    /// built, whatever depth it was built at.
    private var recursiveDeclarations: [GeneratorTarget: RecursiveHelper] = [:]

    /// Every recursive helper this resolver emitted, sorted for stable output.
    /// A caller writing a stub must emit these **above** the check that calls them.
    public var supportingDeclarations: [String] {
        recursiveHelpers.map(\.declaration)
    }

    /// `supportingDeclarations` with the name of each, in the same order.
    package var recursiveHelpers: [RecursiveHelper] {
        recursiveDeclarations
            .sorted { lhs, rhs in
                lhs.key.name == rhs.key.name
                    ? rhs.key.integers == .bounded
                    : lhs.key.name < rhs.key.name
            }
            .map(\.value)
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
        self.universe = TypeUniverse(types: types, aliases: aliases)
        self.integers = integers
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
        failure(for: typeName, from: nil)
    }

    /// Why `typeName`, written inside the type named `scope`, has no generator.
    ///
    /// The overload a `.noStrategy` reason needs: `Outer`'s reason names its
    /// member as written — `` `inner: Inner` resolves to no generator `` — and
    /// a bare `Inner` asked about at module scope is `.notInUniverse`, which is
    /// true there and says nothing about why `Outer.Inner` failed. Ask from
    /// `Outer` and the answer is `Outer.Inner`'s own.
    public func resolutionFailure(forTypeName typeName: String, within scope: String) -> ResolutionFailure? {
        failure(for: typeName, from: scope)
    }

    private func failure(for spelling: String, from scope: String?) -> ResolutionFailure? {
        guard resolve(spelling, from: scope, integers: integers) == nil else { return nil }
        switch universe.lookup(spelling, from: scope) {
        case .failed(let failure): return failure
        case .alias(let key, _): return failures[key]
        case .shape(let shape): return failures[shape.name]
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
        resolve(name, from: nil, integers: integers)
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
        let range = universe.shapesByName[scope].map(integers.inside) ?? integers
        return { name in self.resolve(name, from: scope, integers: range) }
    }

    private func resolve(
        _ spelling: String,
        from scope: String?,
        integers: IntegerRange,
        following aliasNames: Set<String> = []
    ) -> DerivationStrategist.ComposedGenerator? {
        switch universe.lookup(spelling, from: scope) {
        case .failed:
            return nil

        case let .alias(key, underlying):
            // An alias is never where a type repeats: in `typealias Kids =
            // [Node]` that is `Node`. And its answer isn't kept: inside `Node` it
            // holds a call that means nothing outside `Node`'s helper.
            guard !aliasNames.contains(key) else { return nil }
            // Its underlying spelling is read where the alias was declared:
            // `Account.ID = Handle` means what `Handle` means inside `Account`.
            let declaringScope = key.split(separator: ".").dropLast().joined(separator: ".")
            let result = DerivationStrategist.composedGenerator(forTypeName: underlying, integers: integers) { inner in
                self.resolve(
                    inner,
                    from: declaringScope.isEmpty ? nil : declaringScope,
                    integers: integers,
                    following: aliasNames.union([key])
                )
            }
            if result == nil { failures[key] = .aliasUnresolved(underlying: underlying) }
            return result

        case .shape(let shape):
            return generator(for: shape, as: GeneratorTarget(name: shape.name, integers: integers.inside(shape)))
        }
    }

    private func generator(
        for shape: TypeShape,
        as target: GeneratorTarget
    ) -> DerivationStrategist.ComposedGenerator? {
        if let known = memo[target] { return known }
        if open.contains(target) { return call(to: target) }
        if shape.hasUserGen {
            return DerivationStrategist.ComposedGenerator(expression: "\(shape.name).gen()")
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
    private func call(to target: GeneratorTarget) -> DerivationStrategist.ComposedGenerator {
        open.ask(for: target)
        return DerivationStrategist.ComposedGenerator(
            plan: .selfReference(typeName: target.name, helperName: target.helperName)
        )
    }

    /// `shape`'s own generator, or nil and a reason in `failures`.
    private func body(of shape: TypeShape, as target: GeneratorTarget) -> Body? {
        // Every spelling in the shape was written inside it, so it is read from
        // the shape's own scope outward.
        var shape = shape
        shape.skippedInitializers = skippedInitializers[target] ?? 0
        let strategy = DerivationStrategist.strategy(
            for: shape,
            resolve: { self.resolve($0, from: shape.name, integers: target.integers) },
            integers: target.integers
        )
        if case .todo(let reason) = strategy {
            failures[shape.name] = .noStrategy(reason: reason)
            return nil
        }
        let expression = GeneratorExpressionEmitter.expression(typeName: shape.name, strategy: strategy)
        let functions = RecursiveGeneratorEmitter.recursionPoints(in: expression)
        return Body(
            expression: expression,
            imports: strategy.requiredImports,
            calls: open.asked.filter { functions.contains($0.helperName) }
        )
    }

    /// Records the answer for every type of a complete group. If drawing from
    /// it would never end, it records only what that rules out.
    private func settle(_ entries: [OpenTypes<GeneratorTarget, Body>.Entry], integers: IntegerRange) {
        let bodies = entries.compactMap { entry in entry.body.map { (target: entry.id, body: $0) } }
        if let only = bodies.first, bodies.count == 1, only.body.calls.isEmpty {
            memo[only.target] = DerivationStrategist.ComposedGenerator(
                expression: only.body.expression,
                requiredImports: only.body.imports
            )
            return
        }
        let group = RecursiveGroup(
            expressions: Dictionary(uniqueKeysWithValues: bodies.map { ($0.target.name, $0.body.expression) }),
            integers: integers
        )
        let endless = Set(group.endlessTypes().map { GeneratorTarget(name: $0, integers: integers) })
        guard endless.isEmpty else {
            ruleOut(endless)
            return
        }
        // Whoever calls one of the functions needs what all of them name.
        let imports = bodies.reduce(into: Set<String>()) { $0.formUnion($1.body.imports) }
        for (typeName, helper) in group.helpers() {
            let target = GeneratorTarget(name: typeName, integers: integers)
            recursiveDeclarations[target] = helper
            memo[target] = DerivationStrategist.ComposedGenerator(
                plan: .recursive(
                    typeName: typeName,
                    helperName: helper.name,
                    declaration: helper.declaration,
                    imports: imports
                )
            )
        }
    }

    /// Breaks the circles that `endless` types make. One that has an initializer
    /// outside them uses that from now on, and the others may then be made of
    /// it. If there is no such type, none of them can be made.
    ///
    /// Types with an initializer that needs no open type at all go first, since
    /// an open one may still turn out not to work. That can still leave a type
    /// without a generator that another order of asking gives it, but only in
    /// rare sets of types with several initializers each.
    private func ruleOut(_ endless: Set<GeneratorTarget>) {
        let ways = endless.compactMap { target in
            wayOut(for: target, outOf: endless).map { (target: target, skipped: $0.skipped, isSure: $0.isSure) }
        }
        let sure = ways.filter(\.isSure)
        for way in sure.isEmpty ? ways : sure { skippedInitializers[way.target] = way.skipped }
        guard ways.isEmpty else { return }
        for target in endless {
            failures[target.name] = .unterminatedRecursion
            memo[target] = .some(nil)
        }
    }

    /// How many initializers `target` has to skip to need none of `endless`
    /// without a list, set or optional around it, or nil if skipping doesn't help.
    /// It is sure to work when it needs no open type in any other way either.
    private func wayOut(
        for target: GeneratorTarget,
        outOf endless: Set<GeneratorTarget>
    ) -> (skipped: Int, isSure: Bool)? {
        guard let shape = universe.shapesByName[target.name] else { return nil }
        let before = (skipped: skippedInitializers[target], failure: failures[target.name])
        let openTypes = open.retry(target)
        defer {
            open.endRetry(keeping: openTypes)
            skippedInitializers[target] = before.skipped
            failures[target.name] = before.failure
        }
        let functions = Set(endless.map(\.helperName))
        for count in stride(from: (before.skipped ?? 0) + 1, through: shape.initializers.count, by: 1) {
            skippedInitializers[target] = count
            guard let body = body(of: shape, as: target) else { return nil }
            let needed = RecursiveGeneratorEmitter.recursionPoints(in: body.expression, bareOnly: true)
            if needed.isDisjoint(with: functions) { return (count, body.calls.isEmpty) }
        }
        return nil
    }
}
