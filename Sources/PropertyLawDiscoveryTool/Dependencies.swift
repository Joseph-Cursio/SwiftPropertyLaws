import PropertyLawCore
import SwiftSyntax

/// What the scan read of the target's dependencies, kept apart by module.
///
/// **Two modules may each have a type of one name, and they are different
/// types.** In one table, the target's `Node` was given the conformances of a
/// dependency's (found by PRD §8 Pass 1: Sitrep and Yams), and of two
/// dependencies' `SourceLocation`s a test called the wrong one's initializer.
/// Which one a name means depends on what the file it stands in imports, so
/// that is kept too (`TypeHome`).
struct Dependencies {
    typealias File = (file: ModuleScanner.ScannedFile, tree: SourceFileSyntax)

    /// The declared types of each module. The key is `nil` for the files that
    /// the caller didn't give a module.
    private var types: [String?: [String: ModuleScanner.TypeAggregate]] = [:]
    private(set) var aliases: [ScannedAlias] = []
    private(set) var plan = ImportPlan()
    /// The target's own top-level names that stand outside `#if`. One inside
    /// may be the stand-in for a dependency's type where that can't be imported.
    private var certainNames: Set<String> = []

    init(_ files: [File]) {
        for (file, tree) in files {
            let imports = FileImports(tree)
            if !file.isContext || file.module != nil {
                let module = file.isContext ? file.module : nil
                plan.exportedNames[module, default: [:]].merge(imports.exportedNames) { $0.union($1) }
            }
            if !file.isContext {
                let names = TopLevelName.all(in: tree).filter(\.isOwn)
                plan.exportedByTarget.formUnion(imports.exported)
                plan.ownNames.formUnion(names.map(\.name))
                certainNames.formUnion(names.filter { !$0.isConditional }.map(\.name))
            } else if let module = file.module {
                plan.exports[module, default: []].formUnion(imports.exported)
                plan.publicNames[module, default: []]
                    .formUnion(TopLevelName.all(in: tree).filter(\.isPublic).map(\.name))
            }
        }
        for (file, tree) in files where file.isContext {
            let context = ModuleScanner.RecordingContext(file: file, tree: tree, home: home(of: file, tree))
            ModuleScanner.absorb(tree, in: context, into: &types[file.module, default: [:]], &aliases)
        }
        for module in types.keys { narrowNestedTypes(in: module) }
        addGenerators(inFilesSeenFrom: files.filter { !$0.file.isContext }.map { home(of: $0.file, $0.tree) })
    }

    /// The names that a test can't use for a dependency's type, because they
    /// mean something else there. `typealias Price = Shop.Price` doesn't count.
    func takenNames(besides aliases: [ScannedAlias]) -> Set<String> {
        let namesakes = aliases.filter { !$0.home.isForeign && $0.moduleOfNamesake != nil }.map(\.name)
        let declared = plan.publicNames.values.reduce(into: Set<String>()) { $0.formUnion($1) }
        return certainNames.subtracting(namesakes).union(ImportPlan.usedInGenerators.intersection(declared))
    }

    /// Whose file it is, and the modules that its names can come from.
    ///
    /// An `@_exported import` in one file of a module counts for its others.
    func home(of file: ModuleScanner.ScannedFile, _ tree: SourceFileSyntax) -> TypeHome {
        let passedOn = file.isContext ? file.module.flatMap { plan.exports[$0] } ?? [] : plan.exportedByTarget
        let imports = FileImports(tree)
        let visible = plan.closure(of: imports.modules.union(passedOn))
        var names = imports.names
        for module in visible.map(Optional.some) + [file.isContext ? file.module : nil] {
            names.merge(plan.exportedNames[module] ?? [:]) { $0.union($1) }
        }
        return TypeHome(
            isForeign: file.isContext,
            module: file.module,
            visibleModules: visible,
            namedImports: names.mapValues(plan.closure(of:)),
            passesOn: plan.closure(of: passedOn).subtracting([file.module].compactMap(\.self))
        )
    }

    /// Gives the types that the target only extends what their declaration
    /// says, and returns the shapes of all the others.
    ///
    /// `ownAliases` are the target's.
    func complete(
        _ own: inout [String: ModuleScanner.TypeAggregate],
        ownAliases: [ScannedAlias]
    ) -> [TypeShape] {
        var extended: [String: Set<String?>] = [:]
        for (name, aggregate) in own where aggregate.typeKind == nil {
            let found = declarations(of: name, seenFrom: aggregate.home, ownAliases: ownAliases)
            guard found.count == 1, let (key, declared) = found.first else {
                let modules = found.compactMap(\.type.home.module).sorted()
                // A test can't name the types inside it either.
                for inner in own.keys where inner == name || inner.hasPrefix(name + ".") {
                    own[inner]?.possibleModules = modules
                }
                continue
            }
            if key == name { extended[name, default: []].insert(declared.home.module) }
            own[name] = declared
                .adding(conformances(of: key, seenFrom: aggregate.home, butNotIn: declared.home.module))
                .adding(aggregate)
        }
        return types.keys.sorted { ($0 ?? "") < ($1 ?? "") }.flatMap { module in
            let declared = types[module, default: [:]].filter { name, aggregate in
                aggregate.typeKind != nil && extended[name]?.contains(module) != true
            }
            return ModuleScanner.makeShapes(from: declared).values.sorted { $0.name < $1.name }
        }
    }

    private typealias Found = (name: String, type: ModuleScanner.TypeAggregate)

    /// The types that `name` can mean in an extension in a file of `home`, each
    /// with its name in its own module. A public one comes first. An internal
    /// one is found too, so that the reason for skipping it can say so.
    private func declarations(
        of name: String,
        seenFrom home: TypeHome,
        ownAliases: [ScannedAlias]
    ) -> [Found] {
        let outermost = String(name.prefix { $0 != "." })
        // `typealias Price = Shop.Price` is the same type by the same name.
        if let alias = ownAliases.first(where: { $0.name == outermost }), let module = alias.moduleOfNamesake {
            return declared(name, in: module).map { [(name, $0)] } ?? []
        }
        // An extension of the target's own protocol or typealias.
        guard !certainNames.contains(outermost) else { return [] }
        let visible = home.meant(by: name, among: types.values.compactMap { $0[name] }.filter { $0.typeKind != nil })
        if !visible.isEmpty { return visible.map { (name, $0) } }
        let namesakes = home.meant(by: outermost, among: aliases.filter { $0.name == outermost && $0.isPublic })
        if namesakes.count == 1, let module = namesakes[0].moduleOfNamesake {
            return declared(name, in: module).map { [(name, $0)] } ?? []
        }
        // `extension Shop.Price`, where `Shop` is the module.
        let rest = String(name.dropFirst(outermost.count + 1))
        guard let type = declared(rest, in: outermost), home.reaches(type.home) else { return [] }
        return [(rest, type)]
    }

    /// The type of that name in `module`, or in one that it passes on.
    private func declared(_ name: String, in module: String) -> ModuleScanner.TypeAggregate? {
        let modules = [module] + plan.closure(of: [module]).subtracting([module]).sorted()
        return modules.lazy.compactMap { types[$0]?[name] }.first { $0.typeKind != nil }
    }

    /// The module that `name` starts with, as in `extension Shop.Price`, if a
    /// test can write `Price` for it and mean the same.
    ///
    /// It can't if the target has a `Price` too, or if `Shop` is also a type.
    /// `declaredIn` is where `Price` is, which may be a module that `Shop`
    /// passes on.
    func qualifier(of name: String) -> (module: String, declaredIn: String)? {
        let parts = name.split(separator: ".").map(String.init)
        guard parts.count > 1, plan.publicNames[parts[0]] != nil, !plan.ownNames.contains(parts[1]),
              !plan.ownNames.contains(parts[0]), !plan.publicNames.values.contains(where: { $0.contains(parts[0]) }),
              let declaring = declared(parts[1], in: parts[0])?.home.module else { return nil }
        return (parts[0], declaring)
    }

    /// Gives a type the `gen()` that an extension in another dependency has, if
    /// a file of the target imports that one.
    private mutating func addGenerators(inFilesSeenFrom homes: [TypeHome]) {
        for (module, extended) in types {
            guard let module else { continue }
            for (name, aggregate) in extended where aggregate.typeKind == nil && aggregate.hasUserGen {
                guard homes.contains(where: { $0.visibleModules?.contains(module) ?? true }) else { continue }
                let all = types.values.compactMap { $0[name] }.filter { $0.typeKind != nil }
                let meant = aggregate.home.meant(by: name, among: all)
                guard meant.count == 1, !meant[0].hasUserGen else { continue }
                types[meant[0].home.module]?[name]?.hasUserGen = true
                types[meant[0].home.module]?[name]?.generatorModule = module
            }
        }
    }

    /// What other dependencies declare in extensions of the type.
    private func conformances(
        of name: String,
        seenFrom home: TypeHome,
        butNotIn declaring: String?
    ) -> ModuleScanner.TypeAggregate {
        var result = ModuleScanner.TypeAggregate()
        for module in types.keys.sorted(by: { ($0 ?? "") < ($1 ?? "") }) where module != declaring {
            guard let extensions = types[module]?[name], extensions.typeKind == nil,
                  home.reaches(extensions.home) else { continue }
            result.inheritedNames += extensions.inheritedNames
        }
        return result
    }

    /// A type is never more public than the types around it, whatever it says.
    private mutating func narrowNestedTypes(in module: String?) {
        guard let all = types[module] else { return }
        for name in all.keys where name.contains(".") {
            var around = name.split(separator: ".").dropLast()
            while !around.isEmpty {
                if let container = all[around.joined(separator: ".")], container.typeKind != nil,
                   !DependencyInterface.isPublic(container.accessLevel) {
                    types[module]?[name]?.accessLevel = container.accessLevel
                }
                around.removeLast()
            }
        }
    }
}
