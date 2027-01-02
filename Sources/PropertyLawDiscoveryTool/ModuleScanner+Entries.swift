import PropertyLawCore

extension ModuleScanner {
    struct Derived {
        let entries: [ConformanceMap.Entry]
        let helpers: [RecursiveHelper]
        let universe: ScannedUniverse
    }

    /// Gives each type its generator, by `makeEntries`.
    ///
    /// A file can't name two types `Price` from two dependencies. If the
    /// generators need both, neither is used, and the types that hold them go
    /// without.
    ///
    /// The types that get no test have a resolver of their own, which
    /// `makeEntries` gets second. The functions that it makes aren't written.
    static func derive(
        from universe: ScannedUniverse,
        suppressions: Set<String>,
        makeEntries: (GeneratorResolver, GeneratorResolver) -> [ConformanceMap.Entry]
    ) -> Derived {
        var universe = universe
        while true {
            let resolver = universe.makeResolver()
            let entries = makeEntries(resolver, universe.makeResolver())
            let names = namesOfSeveralTypes(
                in: entries.filter { isTested($0.typeName, $0.conformances, suppressions) }
            ).union(resolver.recursiveNamesOfSeveralTypes)
            guard !names.isSubset(of: universe.takenNames) else {
                // The resolver builds a helper when an entry first needs it, so
                // before `makeEntries` it has none.
                return Derived(entries: entries, helpers: resolver.recursiveHelpers, universe: universe)
            }
            universe.takenNames.formUnion(names)
        }
    }

    /// Whether one of `checks` is written for the type. The user can turn off
    /// each by itself.
    static func isTested(_ typeName: String, _ checks: Set<KnownProtocol>, _ suppressions: Set<String>) -> Bool {
        checks.contains { check in
            !suppressions.contains(PropertyLawTestStub.testName(conformance: check, typeName: typeName))
        }
    }

    /// The names that the tests of these types would have to import from more
    /// than one module.
    private static func namesOfSeveralTypes(in tested: [ConformanceMap.Entry]) -> Set<String> {
        var modules: [String: Set<String>] = [:]
        for line in tested.reduce(into: Set<String>(), { $0.formUnion($1.imports) }) {
            guard let dot = line.firstIndex(of: ".") else { continue }
            modules[String(line[line.index(after: dot)...]), default: []].insert(ImportPlan.module(of: line))
        }
        return Set(modules.filter { $0.value.count > 1 }.keys)
    }

    static func makeEntries(
        from perType: [String: TypeAggregate],
        shapes shapesByName: [String: TypeShape],
        refinements: Refinements,
        resolverFor: (String, Set<KnownProtocol>) -> GeneratorResolver
    ) -> [ConformanceMap.Entry] {
        // Skipped types stay in the resolver's universe — a `private` helper
        // struct is still a fine *member* type for a public type's generator,
        // and dropping it there would cost derivations that compile perfectly
        // well. Only the emitted suite goes away.
        let usable = perType.sorted { $0.key < $1.key }.filter { typeName, aggregate in
            skipReason(for: typeName, aggregate, refinements: refinements) == nil
        }
        return usable.map { typeName, aggregate -> ConformanceMap.Entry in
            let checks = checks(for: typeName, aggregate, refinements: refinements)
            // `makeShapes(from:)` builds one shape per key of `perType`.
            guard let shape = shapesByName[typeName] else {
                preconditionFailure("no TypeShape for scanned type \(typeName)")
            }
            let resolver = resolverFor(typeName, checks.written)
            return ConformanceMap.Entry(
                typeName: typeName,
                conformances: checks.written,
                provenances: aggregate.provenances.sorted(),
                derivationStrategy: DerivationStrategist.strategy(
                    for: shape,
                    resolve: resolver.resolve(within: shape),
                    integers: .boundedInTypesThatAdd
                ),
                checksLeftOut: checks.leftOut,
                importsToNameIt: resolver.imports(toName: shape)
            )
        }
    }
}
