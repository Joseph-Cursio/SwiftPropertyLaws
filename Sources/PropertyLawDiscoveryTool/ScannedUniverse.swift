import PropertyLawCore

/// Every type and typealias that the scan read, of the target and of its
/// dependencies, for a resolver to find names in.
struct ScannedUniverse: Sendable, Equatable {
    var types: [TypeShape] = []
    var aliases: [ScannedAlias] = []
    /// Names that the generated file can't use for a dependency's type: the
    /// target's own, and those that it would need from two dependencies.
    var takenNames: Set<String> = []
    /// The target's own module, if the caller knows its name.
    var module: String?
    /// The modules that each module passes on.
    var exports: [String: Set<String>] = [:]

    func makeResolver() -> GeneratorResolver {
        GeneratorResolver(
            types: types,
            aliases: aliases,
            takenNames: takenNames,
            integers: .boundedInTypesThatAdd,
            module: module,
            exports: exports
        )
    }

    /// The same types, with what the others show of a property that is written
    /// without its type. `shapes` are some of them, and get it too.
    func readingUntypedProperties(also shapes: inout [String: TypeShape]) -> Self {
        let resolver = makeResolver()
        var result = self
        shapes = shapes.mapValues(resolver.readingUntypedProperties(of:))
        result.types = types.map(resolver.readingUntypedProperties(of:))
        return result
    }
}
