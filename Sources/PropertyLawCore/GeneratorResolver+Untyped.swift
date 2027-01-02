extension GeneratorResolver {
    /// `shape` with the types of the properties that are written without one,
    /// as far as other declarations show them (issue #138):
    /// - a property wrapper chooses the type. In `@Money var price = 9.99` it is
    ///   `Decimal`, and the value alone says `Double`. A generic wrapper leaves
    ///   it to the value;
    /// - `Status.open` is a `Status` if that is an enum with such a case. Any
    ///   other member could be of any type;
    /// - `Page(items: [1, 2])` isn't a `Page` if that is generic. Nothing here
    ///   works out what its parameters are.
    package func readingUntypedProperties(of shape: TypeShape) -> TypeShape {
        var result = shape
        result.storedMembers = shape.storedMembers.map { member in
            guard let clue = member.clue else { return member }
            return StoredMember(
                name: member.name,
                typeName: typeName(of: member, by: clue, in: TypeUniverse.Scope(name: shape.name, home: shape.home)),
                accessLevel: member.accessLevel
            )
        }
        return result
    }

    private func typeName(
        of member: StoredMember,
        by clue: StoredMember.TypeClue,
        in scope: TypeUniverse.Scope
    ) -> String {
        var valueType = member.typeName
        if let wrapper = clue.wrapper {
            let name = String(wrapper.name.prefix { $0 != "<" })
            let found = universe.shape(name, from: scope)
            if let found, let type = found.wrappedValueType {
                // The wrapper may stand in another file, or around a type of its own.
                return universe.spelling(of: type, writtenIn: Self.scope(inside: found), for: scope)
                    ?? StoredMember.unknownTypeName
            }
            // `@Ranged<Float> var ratio = 0.5` says what the number is, in a way
            // that isn't read here. So does a wrapper whose own type wasn't found.
            if name == wrapper.name, found?.isGeneric != false {
                valueType = (found == nil ? wrapper.typeIfUnknown : wrapper.typeIfGeneric)
                    ?? StoredMember.unknownTypeName
            }
        }
        if let value = clue.enumCase, let found = universe.shape(value.type, from: scope),
           found.kind == .enum, !found.isGeneric, found.hasCase(value) {
            return value.type
        }
        if clue.isCalled, universe.shape(valueType, from: scope)?.isGeneric == true {
            return StoredMember.unknownTypeName
        }
        return valueType
    }
}

private extension TypeShape {
    func hasCase(_ value: StoredMember.EnumCaseName) -> Bool {
        enumCases.contains { $0.name == value.name && $0.associatedValues.isEmpty != value.hasValues }
    }
}
