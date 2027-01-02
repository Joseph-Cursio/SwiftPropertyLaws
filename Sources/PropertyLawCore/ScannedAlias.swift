/// A typealias that a scan read at the top level of a file.
package struct ScannedAlias: Sendable, Equatable, ScannedDeclaration {
    package let name: String
    package let underlying: String
    package let accessLevel: AccessLevel
    package let home: TypeHome

    package init(
        name: String,
        underlying: String,
        accessLevel: AccessLevel = .public,
        home: TypeHome = .target
    ) {
        self.name = name
        self.underlying = underlying
        self.accessLevel = accessLevel
        self.home = home
    }

    /// The module whose type this is another name for, if it is the same name:
    /// `Shop` for `typealias Price = Shop.Price`.
    package var moduleOfNamesake: String? {
        let parts = underlying.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count == 2 && parts[1] == name ? String(parts[0]) : nil
    }
}
