/// What happens once every type of a recursive group has a body: each gets a
/// function, or none of them can be made.
extension GeneratorResolver {
    /// Records the answer for every type of a complete group. If drawing from
    /// it would never end, it records only what that rules out.
    func settle(_ entries: [OpenTypes<GeneratorTarget, Body>.Entry], integers: IntegerRange) {
        let bodies = entries.compactMap { entry in entry.body.map { (target: entry.id, body: $0) } }
        if let only = bodies.first, bodies.count == 1, only.body.calls.isEmpty {
            memo[only.target] = DerivationStrategist.ComposedGenerator(
                expression: only.body.expression,
                requiredImports: only.body.imports
            )
            return
        }
        let group = RecursiveGroup(
            expressions: Dictionary(bodies.map { ($0.target.name, $0.body.expression) }) { first, _ in first },
            integers: integers
        )
        // Modules don't import each other in a circle, so the types of a group are
        // all of one module, and each has a name of its own.
        let targets = Dictionary(bodies.map { ($0.target.name, $0.target) }) { first, _ in first }
        let endless = Set(group.endlessTypes().compactMap { targets[$0] })
        guard endless.isEmpty else {
            ruleOut(endless)
            return
        }
        // Whoever calls one of the functions needs what all of them name.
        let imports = bodies.reduce(into: Set<String>()) { $0.formUnion($1.body.imports) }
        for (typeName, helper) in group.helpers() {
            guard let target = targets[typeName] else { continue }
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
            failures[Found(name: target.name, module: target.module)] = .unterminatedRecursion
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
        guard let shape = universe.shape(named: target.name, in: target.module) else { return nil }
        let found = Found(name: target.name, module: target.module)
        let before = (skipped: skippedInitializers[target], failure: failures[found])
        let openTypes = open.retry(target)
        defer {
            open.endRetry(keeping: openTypes)
            skippedInitializers[target] = before.skipped
            failures[found] = before.failure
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
