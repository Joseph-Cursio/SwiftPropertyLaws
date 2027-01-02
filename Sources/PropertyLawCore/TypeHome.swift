/// Where a scan read a type or typealias, and which names that file can use.
///
/// A dependency's type isn't like one of the target's own (issue #149): a test
/// reaches only what is public in it, has to import its module, and a name that
/// is written in it never means a type of the target.
package struct TypeHome: Sendable, Hashable {
    /// Whether a dependency declares it, and not the scanned target.
    package let isForeign: Bool
    /// The dependency's module, or `nil` if the caller didn't say which it is.
    package let module: String?
    /// The modules whose public names mean something in that file, or `nil` if
    /// nobody read its imports. Then every module's do.
    package let visibleModules: Set<String>?
    /// The names that the file imports one by one, as in `import struct
    /// Shop.Price`, each with the modules it can come from. Nothing else of
    /// these modules is visible there.
    package let namedImports: [String: Set<String>]
    /// The modules that its own module passes on with `@_exported import`.
    package let passesOn: Set<String>

    /// The home of a shape that a caller built without one.
    package static let target = Self(isForeign: false, module: nil, visibleModules: nil)

    package init(
        isForeign: Bool,
        module: String?,
        visibleModules: Set<String>?,
        namedImports: [String: Set<String>] = [:],
        passesOn: Set<String> = []
    ) {
        self.isForeign = isForeign
        self.module = module
        self.visibleModules = visibleModules
        self.namedImports = namedImports
        self.passesOn = passesOn
    }

    /// The same home with what the files of `other` import as well.
    package func seeingAlso(_ other: Self) -> Self {
        Self(
            isForeign: isForeign,
            module: module,
            visibleModules: visibleModules.flatMap { these in other.visibleModules.map(these.union) },
            namedImports: namedImports.merging(other.namedImports) { $0.union($1) },
            passesOn: passesOn
        )
    }

    /// The same home with `import struct Shop.Price` for a `name` in a `module`.
    package func importing(_ name: String, from module: String) -> Self {
        let only = Self(isForeign: isForeign, module: self.module, visibleModules: [], namedImports: [name: [module]])
        return seeingAlso(only)
    }

    /// Whether a file here imports anything of the module of `other`. Then the
    /// conformances that it declares count, whatever their type is called.
    package func reaches(_ other: Self) -> Bool {
        guard let itsModule = other.module, let visibleModules else { return true }
        return visibleModules.contains(itsModule) || namedImports.values.contains { $0.contains(itsModule) }
    }

    func isSameModule(as other: Self) -> Bool {
        isForeign == other.isForeign && module == other.module
    }

    /// Which of `declarations`, all called `name` and all of other modules, the
    /// name can mean in a file here. If more than one is left, it isn't clear.
    ///
    /// These are Swift's rules. Without them a name was taken for ambiguous that
    /// the source uses without trouble, and its type got no generator:
    /// - a name that is imported by itself wins over one that a whole module
    ///   brings;
    /// - another package's `package` type isn't seen at all. Which package a
    ///   module is in isn't known here, so it only gives way to a public one;
    /// - a module's own type hides one of that name in a module it passes on.
    package func meant<Declaration: ScannedDeclaration>(
        by name: String,
        among declarations: [Declaration]
    ) -> [Declaration] {
        let named = namedImports[String(name.prefix { $0 != "." })] ?? []
        let isNamed = { (found: Declaration) in found.home.module.map(named.contains) ?? false }
        let visible = declarations.filter { found in
            guard let itsModule = found.home.module, let visibleModules else { return true }
            return visibleModules.contains(itsModule) || isNamed(found)
        }
        let open = visible
            .preferring(isNamed)
            .preferring(\.isPublic)
            .preferring { $0.accessLevel != .package }
        let passedOn = open.reduce(into: Set<String>()) { $0.formUnion($1.home.passesOn) }
        return open.preferring { found in found.home.module.map { !passedOn.contains($0) } ?? true }
    }
}
