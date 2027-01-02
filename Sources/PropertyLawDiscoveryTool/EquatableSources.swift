import PropertyLawCore

/// Tells whether a scanned type may be `Equatable`, and whether a class may be
/// `Sendable`.
///
/// Some checks compare whole values, though the protocol they check doesn't ask
/// for `Equatable`: `struct Settings: Codable` is fine, and
/// `checkCodablePropertyLaws(for: Settings.self, …)` doesn't compile. One such
/// call stops the whole test target from building (issue #122), so discovery
/// leaves it out.
///
/// **It must be sure, though.** Discovery reads source and not types, so it
/// can't always tell where `Equatable` comes from: a superclass from UIKit, a
/// macro, a protocol of a binary framework. Such a type keeps its check. The
/// other way round, it would silently lose a check that compiles, and for a
/// subclass nothing that its author can write would bring it back.
///
/// **So it doesn't work out what a name means.** It asks what the name can't
/// mean, and takes the rest into account. Two names that are written differently
/// may be one type: `Line` in `extension Demo.Order` is `Order.Line`, and a
/// typealias can stand anywhere in a name.
///
/// `Sendable` is asked about in the same way and for the same reason
/// (issue #126): a class keeps its checks unless it is sure to lack it.
struct EquatableSources {
    /// What is asked about a type.
    private enum Trait {
        case equatable, sendable

        func isKnownToBeLacking(in name: String) -> Bool {
            switch self {
            case .equatable: KnownProtocol.isKnownToLackEquatable(name)
            case .sendable: KnownProtocol.isKnown(name, in: SendableProtocols.namesWithoutSendable)
            }
        }

        func mayComeAnyway(with declaration: ConformanceClauses.Declaration) -> Bool {
            switch self {
            case .equatable: declaration.mayBeEquatableAnyway
            case .sendable: declaration.mayBeSendableAnyway
            }
        }
    }

    private typealias Declaration = ConformanceClauses.Declaration
    private typealias Origin = ConformanceClauses.Origin
    private typealias Place = ConformanceClauses.Place

    /// By full name.
    private let declarations: [String: [Declaration]]
    /// What can stand in an inheritance clause, by the last part of its name,
    /// since a clause may leave out the types around it.
    private let inheritable: [String: [Declaration]]
    /// The extensions whose name can only mean the type declared under it, by
    /// that name.
    private var extensions: [String: [Declaration]] = [:]
    /// The others, by the last part of the name of each type they may extend.
    private var unclearExtensions: [String: [Declaration]] = [:]
    private let imports: [ConformanceClauses.Imports]

    init(_ clauses: ConformanceClauses) {
        declarations = Dictionary(grouping: clauses.declarations, by: \.name)
        inheritable = Dictionary(grouping: clauses.declarations.filter { $0.kind != .other }) { declaration in
            Self.lastPart(of: declaration.name)
        }
        imports = clauses.imports
        let declaredNames = Dictionary(grouping: clauses.declarations.filter(\.isAlwaysThere), by: \.place.origin)
            .mapValues { Set($0.map(\.name)) }
        for found in clauses.extensions {
            let isClear = Self.prefixes(of: found.name).allSatisfy { name in
                clauses.aliases[Self.lastPart(of: name)] == nil
                    && declaredNames[found.place.origin]?.contains(name) == true
            }
            if isClear {
                extensions[found.name, default: []].append(found)
                continue
            }
            for last in Self.whatMayBeMeant(by: Self.lastPart(of: found.name), aliases: clauses.aliases) {
                unclearExtensions[last, default: []].append(found)
            }
        }
    }

    /// `false` only if the declaration was read, and every name in it and in its
    /// extensions is known not to bring `Equatable`, however long the chain of
    /// protocols and superclasses.
    func mayBeEquatable(_ typeName: String) -> Bool { mayBe(.equatable, typeName) }

    /// The same for `Sendable` and a class. Swift works it out by itself for a
    /// struct or an enum that isn't public.
    func mayBeSendable(_ className: String) -> Bool { mayBe(.sendable, className) }

    private func mayBe(_ trait: Trait, _ typeName: String) -> Bool {
        let all = declarations[typeName.filter { $0 != "`" }] ?? []
        // The scan ignores a dependency's type when the target has one of the
        // same name. One inside `#if` may only stand in for it.
        let isDeclaredHere = all.contains { $0.place.origin == .target && $0.isAlwaysThere }
        let own = all.filter { !isDeclaredHere || $0.place.origin == .target }
        // For a typealias, the type it stands for would have to be found first.
        guard own.contains(where: { !$0.isConditional }), own.allSatisfy({ $0.kind != .typealias }) else {
            return true
        }
        var open = own.flatMap(withExtensions)
        var seen: Set<Written> = []
        while let declaration = open.popLast() {
            if trait.mayComeAnyway(with: declaration) { return true }
            for name in declaration.inherited
            where seen.insert(Written(name: name, place: declaration.place)).inserted {
                guard let found = meanings(of: name, at: declaration.place, lacking: trait) else { return true }
                open += found.flatMap(withExtensions)
            }
        }
        return false
    }

    /// The declarations that `name` may stand for. Empty for a protocol known not
    /// to bring the trait, and `nil` if it may be something that wasn't read,
    /// such as `Equatable` itself.
    private func meanings(of name: String, at place: Place, lacking trait: Trait) -> [Declaration]? {
        let last = Self.lastPart(of: name)
        let isBare = last == name
        let found = (inheritable[last] ?? []).filter { candidate in
            // A bare name at the top level can't mean something inside a type.
            isVisible(candidate, from: place.origin)
                && !(isBare && place.enclosing.isEmpty && !candidate.place.enclosing.isEmpty)
        }
        if isBare, place.origin == .target, place.enclosing.isEmpty {
            let ofTheTarget = found.filter { $0.place.origin == .target }
            if ofTheTarget.contains(where: \.isAlwaysThere) { return ofTheTarget }
        }
        guard trait.isKnownToBeLacking(in: name)
            || found.contains(where: { isCertain($0, for: name, at: place) }) else { return nil }
        return found
    }

    private func isVisible(_ declaration: Declaration, from origin: Origin) -> Bool {
        declaration.place.origin == origin || (declaration.isPublic && declaration.place.origin != .target)
    }

    /// Whether `name` would mean `candidate` if there were nothing else of that
    /// name. Otherwise it may stand for something in a module that wasn't read,
    /// such as UIKit.
    private func isCertain(_ candidate: Declaration, for name: String, at place: Place) -> Bool {
        // A private one can be seen in its own file.
        guard candidate.isAlwaysThere || (candidate.place.file == place.file && !candidate.isConditional) else {
            return false
        }
        if candidate.place.origin == place.origin {
            // `Line` in `Order` can be `Order.Line`.
            return candidate.name == name
                || Self.prefixes(of: place.enclosing).contains { candidate.name == "\($0).\(name)" }
        }
        guard case .dependency(let module?) = candidate.place.origin else { return false }
        guard candidate.name == name else {
            return name == "\(module).\(candidate.name)" && imports[place.file].modules.contains(module)
        }
        let first = name.split(separator: ".").first.map(String.init) ?? name
        return imports[place.file].names[first].map { $0 == [module] }
            ?? imports[place.file].modules.contains(module)
    }

    private func withExtensions(_ declaration: Declaration) -> [Declaration] {
        let candidates = (extensions[declaration.name] ?? [])
            + (unclearExtensions[Self.lastPart(of: declaration.name)] ?? [])
        // A dependency can't extend a type of the target. It can have a type of
        // the same name, and extend that.
        return [declaration] + candidates.filter { candidate in
            declaration.place.origin != .target || candidate.place.origin == .target
        }
    }

    /// A name as it is written, and where.
    private struct Written: Hashable {
        let name: String
        let place: Place
    }

    /// `last`, and what it stands for if it is a typealias.
    private static func whatMayBeMeant(by last: String, aliases: [String: Set<String>]) -> Set<String> {
        var meant: Set<String> = [last]
        var open = [last]
        while let next = open.popLast() {
            for name in aliases[next] ?? [] where meant.insert(name).inserted {
                open.append(name)
            }
        }
        return meant
    }

    /// `Order` and `Order.Line` for `Order.Line`.
    private static func prefixes(of name: String) -> [String] {
        name.split(separator: ".").reduce(into: []) { found, part in
            found.append(found.last.map { "\($0).\(part)" } ?? String(part))
        }
    }

    static func lastPart(of name: String) -> String {
        name.split(separator: ".").last.map(String.init) ?? name
    }
}
