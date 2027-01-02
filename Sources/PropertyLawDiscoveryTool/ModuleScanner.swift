import Foundation
import PropertyLawCore
import PropertyLawSyntaxSupport
import SwiftParser
import SwiftSyntax

/// Walks every `.swift` file in a target and aggregates type declarations
/// + their inheritance clauses (including extensions in other files) into
/// a single `ConformanceMap`.
///
/// Per-file errors are collected (file unreadable, etc.) rather than fatal
/// — the user gets a partial map plus a `parseFailures` list the emitter
/// can surface in the generated header.
enum ModuleScanner {

    /// - Parameters:
    ///   - sourceFiles: the target's own sources. Types recorded from these get
    ///     an emitted suite.
    ///   - contextFiles: sources of the target's **dependencies**. Read for
    ///     declarations only — they enrich the resolver universe and tell the
    ///     diagnostics what a type actually is, but never produce a suite of
    ///     their own.
    ///
    /// **Why the split exists.** A per-target scan reaches types it can only see
    /// *extended*: `AccessorBlockSyntax` is declared in `SwiftSyntax` and
    /// extended in `SwiftParser`, so scanning `SwiftParser` alone knows nothing
    /// about it — no members, no initializers, not even its kind. Measured on
    /// swift-syntax: **114 of `SwiftParser`'s 199 detected types had no
    /// declaration in the target.** Handing the scan its dependencies' sources
    /// drops that to 46, and the rest are stdlib or out-of-scan modules.
    ///
    /// Merging the two lists into one would be the wrong fix: it also emits a
    /// suite for every dependency type, so `SwiftParser`'s generated file would
    /// carry 842 suites instead of 199 and duplicate every one that
    /// `SwiftSyntax`'s own run already emits. Context is for *knowing*, not for
    /// testing.
    ///
    /// `module` is the target's, as `extension Demo.Order` may name it.
    /// `suppressions` are the tests that the user turned off. What only they
    /// need can't be in the way of another test.
    static func scan(
        sourceFiles: [String],
        contextFiles: [String] = [],
        module: String? = nil,
        suppressions: Set<String> = []
    ) -> ConformanceMap {
        let (parsedByFile, failures) = parse(orderedFiles(sourceFiles: sourceFiles, contextFiles: contextFiles))
        let ownFiles = parsedByFile.filter { !$0.file.isContext }
        let dependencies = Dependencies(parsedByFile)
        var aliases = dependencies.aliases
        var perType: [String: TypeAggregate] = [:]
        for (file, parsed) in ownFiles {
            let context = RecordingContext(
                file: file,
                tree: parsed,
                home: dependencies.home(of: file, parsed),
                qualifier: dependencies.qualifier(of:)
            )
            absorb(parsed, in: context, into: &perType, &aliases)
        }
        let foreignShapes = dependencies.complete(&perType, ownAliases: aliases.filter { !$0.home.isForeign })
        let refinements = Refinements(files: parsedByFile, module: module)
        refinements.markConcreteGenerators(in: &perType)
        var shapes = makeShapes(from: perType)
        let universe = ScannedUniverse(
            types: foreignShapes + shapes.values.sorted { $0.name < $1.name },
            aliases: aliases,
            takenNames: dependencies.takenNames(besides: aliases),
            module: module,
            exports: dependencies.plan.closures
        ).readingUntypedProperties(also: &shapes)
        let derived = derive(from: universe, suppressions: suppressions) { resolver, others in
            makeEntries(from: perType, shapes: shapes, refinements: refinements) { name, checks in
                isTested(name, checks, suppressions) ? resolver : others
            }
        }
        return ConformanceMap(
            entries: derived.entries,
            parseFailures: failures,
            skippedTypes: skippedTypes(in: perType, refinements: refinements),
            witnesses: makeWitnesses(from: perType),
            memberFunctions: makeMemberFunctions(from: perType),
            topLevelFunctions: ownFiles.flatMap { RoundTripFinder.findTopLevel(in: $0.tree) },
            shapesByName: shapes,
            universe: derived.universe,
            importPlan: dependencies.plan,
            recursiveHelpers: derived.helpers
        )
    }

    /// Reads the files in the order given, and notes those that can't be read.
    private static func parse(
        _ files: [ScannedFile]
    ) -> (parsed: [Dependencies.File], failures: [ConformanceMap.ParseFailure]) {
        var failures: [ConformanceMap.ParseFailure] = []
        let parsed = files.compactMap { file -> Dependencies.File? in
            do {
                return (file, Parser.parse(source: try String(contentsOfFile: file.path, encoding: .utf8)))
            } catch {
                failures.append(ConformanceMap.ParseFailure(
                    filePath: file.path,
                    message: "could not read file: \(error.localizedDescription)"
                ))
                return nil
            }
        }
        return (parsed, failures)
    }

    /// Walks one parsed file's top-level statements into the aggregate.
    static func absorb(
        _ parsed: SourceFileSyntax,
        in context: RecordingContext,
        into perType: inout [String: TypeAggregate],
        _ aliases: inout [ScannedAlias]
    ) {
        let home = context.home
        for statement in parsed.statements {
            if let alias = statement.item.as(TypeAliasDeclSyntax.self) {
                aliases.append(ScannedAlias(
                    name: alias.name.text,
                    underlying: alias.initializer.value.trimmedDescription,
                    accessLevel: home.isForeign
                        ? DependencyInterface.access(of: alias.modifiers, alias.attributes, inExtension: nil)
                        : MemberBlockInspector.accessLevel(of: alias.modifiers),
                    home: home
                ))
            }
            accumulate(statement: statement.item, context: context, into: &perType)
        }
    }

    /// Context first, then target sources — both sorted, so the scan order and
    /// therefore the output are deterministic.
    static func orderedFiles(
        sourceFiles: [String],
        contextFiles: [String]
    ) -> [ScannedFile] {
        let context = contextFiles
            .sorted()
            .map(attributed)
            .map { ScannedFile(path: $0.path, module: $0.module, isContext: true) }
        let target = sourceFiles.sorted().map { ScannedFile(path: $0, module: nil, isContext: false) }
        return context + target
    }

    /// One file the scan will read, and what the scan knows about where it came
    /// from.
    struct ScannedFile {
        let path: String
        /// Module attributed by the caller (`Module=path`); `nil` for target
        /// files and unattributed context.
        let module: String?
        let isContext: Bool
    }

    /// Splits a `Module=path` context entry.
    ///
    /// A bare path (no `=`) is kept unattributed, so a caller that does not
    /// know or care which module a file belongs to keeps working. The split is
    /// on the **first** `=` and only when the left side looks like a module
    /// name — a path may legitimately contain `=`, and misreading one as a
    /// module would silently emit an import for a directory.
    static func attributed(_ entry: String) -> (path: String, module: String?) {
        guard let separator = entry.firstIndex(of: "=") else { return (entry, nil) }
        let candidate = String(entry[entry.startIndex ..< separator])
        let isModuleName = !candidate.isEmpty
            && !candidate.contains("/")
            && !candidate.contains(".")
        guard isModuleName else { return (entry, nil) }
        return (String(entry[entry.index(after: separator)...]), candidate)
    }

    private static func makeWitnesses(
        from perType: [String: TypeAggregate]
    ) -> [String: WitnessSet] {
        var result: [String: WitnessSet] = [:]
        for (name, aggregate) in perType where aggregate.witnesses != WitnessSet() {
            result[name] = aggregate.witnesses
        }
        return result
    }

    private static func makeMemberFunctions(
        from perType: [String: TypeAggregate]
    ) -> [String: [FunctionSignature]] {
        var result: [String: [FunctionSignature]] = [:]
        for (name, aggregate) in perType where !aggregate.memberFunctions.isEmpty {
            result[name] = aggregate.memberFunctions
        }
        return result
    }

    /// Per-type aggregator — collects inheritance names + provenance
    /// records + decl-kind + gen() presence + witness signatures across
    /// primary decl and any extensions seen in any file. Module-internal so
    /// `makeShapes` (in `ModuleScanner+Shapes.swift`) can consume it.
    struct TypeAggregate: ScannedDeclaration {
        var inheritedNames: [String] = []
        var provenances: [ConformanceMap.Provenance] = []
        /// First primary-decl kind we encountered for this type. Stays
        /// `nil` if only extensions were seen (rare; extensions of types
        /// declared in other modules).
        var typeKind: TypeShape.Kind?
        /// Where the **primary declaration** is. Until one is seen, the files
        /// that extend the type, with what any of them imports.
        var home: TypeHome = .target
        /// The modules that may hold the declaration, if the scan can't tell
        /// which of them does.
        var possibleModules: [String] = []
        /// Module of the primary declaration, when that is not the target's.
        /// Drives the foreign-access skip rule.
        var declaringModule: String? { home.isForeign ? home.module : nil }
        /// Access level of the primary declaration. `.implicit` until a
        /// primary decl is seen — an extension never restates it.
        var accessLevel: AccessLevel = .implicit
        var hasUserGen: Bool = false
        /// The module of the `gen()`, if it isn't the type's own.
        var generatorModule: String?
        /// Generic, with a `gen()` that fixes the parameters.
        var hasConcreteGenerator = false
        var isGeneric = false
        /// For a property wrapper.
        var wrappedValueType: String?
        /// Stored properties from the primary decl (extensions can't
        /// add stored properties in Swift, so only the primary decl
        /// contributes). Stays empty when only extensions are seen.
        var storedMembers: [StoredMember] = []
        /// `true` if the primary decl's body contains any `init(...)`.
        /// PRD §5.7 Strategy 3 falls through when this is set, since
        /// Swift suppresses the synthesized memberwise init.
        var hasUserInit: Bool = false
        /// Initializer signatures from the primary decl, for the Tier 6
        /// `initializerBased` strategy. Empty unless a primary struct decl
        /// contributed them.
        var initializers: [InitializerSignature] = []
        /// Enum cases from the primary decl, for the Tier 4 `enumCases`
        /// strategy. Empty unless a primary enum decl contributed them.
        var enumCases: [EnumCase] = []
        /// Element-wise OR of witnesses seen in primary decl + every
        /// extension. PRD §5.4 advisory suggestions read from here.
        var witnesses = WitnessSet()
        /// Concatenation of member function signatures seen across the
        /// primary decl and every extension. Order is the scan order
        /// (file path ascending, declaration order within each file)
        /// so output stays deterministic. PRD §5.5 round-trip
        /// suggestions read from here.
        var memberFunctions: [FunctionSignature] = []
    }

    /// Bundles file-level scanning context so `recordType` stays under
    /// the function-parameter-count lint.
    struct RecordingContext {
        let filePath: String
        let converter: SourceLocationConverter
        /// Whose file it is. A dependency's is recorded for knowledge, never for
        /// emission. See `scan(sourceFiles:contextFiles:module:suppressions:)`.
        var home: TypeHome
        /// See `Dependencies.qualifier(of:)`.
        let qualifier: Qualifier

        init(
            file: ScannedFile,
            tree: SourceFileSyntax,
            home: TypeHome,
            qualifier: @escaping Qualifier = { _ in nil }
        ) {
            filePath = file.path
            converter = SourceLocationConverter(fileName: file.path, tree: tree)
            self.home = home
            self.qualifier = qualifier
        }
    }

    typealias Qualifier = (String) -> (module: String, declaredIn: String)?

    /// True when `memberBlock` declares a `static func gen()` method.
    /// The plugin sees the whole module so this catches gen() defined in
    /// the primary body OR in any extension.
    static func hasGenMethod(in memberBlock: MemberBlockSyntax) -> Bool {
        for member in memberBlock.members {
            guard let funcDecl = member.decl.as(FunctionDeclSyntax.self) else { continue }
            guard funcDecl.name.text == "gen" else { continue }
            let isStatic = funcDecl.modifiers.contains { mod in
                mod.name.tokenKind == .keyword(.static)
            }
            if isStatic { return true }
        }
        return false
    }

    /// Single-record-call payload — keeps `record` under the
    /// function-parameter-count lint.
    struct RecordRequest {
        let name: String
        let accessLevel: AccessLevel
        let inheritance: InheritanceClauseSyntax?
        let node: Syntax
        let kind: ConformanceMap.ProvenanceKind
        let typeKind: TypeShape.Kind?
        let hasUserGen: Bool
        let storedMembers: [StoredMember]
        let hasUserInit: Bool
        let isGeneric: Bool
        let wrappedValueType: String?
        let initializers: [InitializerSignature]
        let enumCases: [EnumCase]
        let witnesses: WitnessSet
        let memberFunctions: [FunctionSignature]
    }

    static func record(
        _ request: RecordRequest,
        context: RecordingContext,
        into perType: inout [String: TypeAggregate]
    ) {
        var aggregate = perType[request.name] ?? TypeAggregate()
        if let inheritance = request.inheritance {
            for inheritedType in inheritance.inheritedTypes {
                aggregate.inheritedNames.append(inheritedType.type.trimmedDescription)
            }
        }
        let location = request.node.startLocation(converter: context.converter)
        aggregate.provenances.append(ConformanceMap.Provenance(
            filePath: context.filePath,
            line: location.line,
            kind: request.kind
        ))
        // Set typeKind from the primary decl, never from an extension.
        if let primaryKind = request.typeKind {
            aggregate.typeKind = primaryKind
            aggregate.accessLevel = request.accessLevel
            aggregate.isGeneric = request.isGeneric
            aggregate.wrappedValueType = request.wrappedValueType
            aggregate.home = context.home
        } else if aggregate.typeKind == nil {
            let isFirst = aggregate.provenances.count == 1
            aggregate.home = isFirst ? context.home : context.home.seeingAlso(aggregate.home)
        }
        // hasUserGen latches once true — gen() seen anywhere wins.
        if request.hasUserGen { aggregate.hasUserGen = true }
        // Stored members & user-init come from the primary decl only;
        // extensions pass empty/false so the OR-combine below is a no-op.
        if !request.storedMembers.isEmpty {
            aggregate.storedMembers = request.storedMembers
        }
        if request.hasUserInit { aggregate.hasUserInit = true }
        // Initializers come from the primary decl only (extensions pass []).
        if !request.initializers.isEmpty {
            aggregate.initializers = request.initializers
        }
        if !request.enumCases.isEmpty {
            aggregate.enumCases = request.enumCases
        }
        aggregate.witnesses.merge(request.witnesses)
        aggregate.memberFunctions.append(contentsOf: request.memberFunctions)
        perType[request.name] = aggregate
    }
}
