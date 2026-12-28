// swiftlint:disable unused_declaration - SetAlgebra asks for them, and only the laws call them

/// The rest of `SetAlgebra`, which `Set` does right.
extension ProductTags {
    func contains(_ name: String) -> Bool { names.contains(name) }
    func intersection(_ other: Self) -> Self { Self(names: names.intersection(other.names)) }
    func symmetricDifference(_ other: Self) -> Self { Self(names: names.symmetricDifference(other.names)) }

    mutating func insert(_ name: String) -> (inserted: Bool, memberAfterInsert: String) { names.insert(name) }
    mutating func remove(_ name: String) -> String? { names.remove(name) }
    mutating func update(with name: String) -> String? { names.update(with: name) }
    mutating func formIntersection(_ other: Self) { names.formIntersection(other.names) }
    mutating func formSymmetricDifference(_ other: Self) { names.formSymmetricDifference(other.names) }
}

// swiftlint:enable unused_declaration
