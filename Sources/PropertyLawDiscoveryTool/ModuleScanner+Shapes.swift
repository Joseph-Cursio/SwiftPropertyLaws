import PropertyLawCore

extension ModuleScanner {

    /// One `TypeShape` per scanned type, keyed by name — the whole-module
    /// universe the Tier 3 `GeneratorResolver` recurses over. `.struct` is the
    /// default kind when only extensions were seen (the strategist falls
    /// through to `.todo` anyway in that case).
    static func makeShapes(
        from perType: [String: TypeAggregate]
    ) -> [String: TypeShape] {
        var shapes: [String: TypeShape] = [:]
        for (typeName, aggregate) in perType {
            var shape = TypeShape(
                name: typeName,
                kind: aggregate.typeKind ?? .struct,
                inheritedTypes: aggregate.inheritedNames,
                hasUserGen: aggregate.hasUserGen,
                storedMembers: aggregate.storedMembers,
                hasUserInit: aggregate.hasUserInit,
                initializers: aggregate.initializers,
                enumCases: aggregate.enumCases,
                accessLevel: aggregate.accessLevel,
                // `typeKind` is set only from a primary declaration, so its
                // absence is exactly "we never saw this type declared".
                hasPrimaryDeclaration: aggregate.typeKind != nil
            )
            shape.home = aggregate.home
            shape.isGeneric = aggregate.isGeneric
            shape.wrappedValueType = aggregate.wrappedValueType
            shape.generatorModule = aggregate.generatorModule
            shapes[typeName] = shape
        }
        return shapes
    }
}

extension ModuleScanner.TypeAggregate {
    /// What a dependency's declaration says, with what extensions elsewhere add
    /// to it.
    ///
    /// The functions are only the extensions' own. Advice is about the target's
    /// code, and not about what a dependency wrote (issue #152).
    func adding(_ extensions: Self) -> Self {
        var result = self
        result.inheritedNames += extensions.inheritedNames
        result.provenances += extensions.provenances
        result.hasUserGen = hasUserGen || extensions.hasUserGen
        result.witnesses = extensions.witnesses
        result.memberFunctions = extensions.memberFunctions
        return result
    }
}
