import PropertyLawCore
import SwiftSyntax

/// Why a detected type gets no emitted suite.
///
/// All reasons mean the same thing operationally — the generated file would
/// not compile — and the first ones were invisible until `@testable import` landed. While
/// the file imported no module at all, every suite failed at "cannot find type
/// in scope", which masked every subtler reason behind it.
///
/// Split from `ModuleScanner.swift` to keep that file under the 400-line lint,
/// following the `ModuleScanner+Shapes.swift` precedent.
extension ModuleScanner {

    /// What the scan knows about conformances beyond the clause of the type
    /// itself.
    struct Refinements {
        /// Protocols that refine `Sendable`. See `SendableProtocols`.
        let sendable: Set<String>
        let equatable: EquatableSources
        let generics: GenericTypes

        /// `module` is the scanned target's own, if the caller knows it.
        init(files: [(file: ScannedFile, tree: SourceFileSyntax)], module: String?) {
            sendable = SendableProtocols.refining(in: files.map(\.tree))
            let clauses = ConformanceClauses(files: files.map { file, tree in
                (tree, file.isContext ? .dependency(module: file.module) : .target)
            })
            equatable = EquatableSources(clauses)
            var modules = Set(files.compactMap(\.file.module))
            if let module { modules.insert(module) }
            generics = GenericTypes(clauses, modules: modules)
        }

        /// Lets a generic type keep its checks if its `gen()` says what the
        /// parameters are. The scan passes over an extension with a `where`
        /// clause, where that one usually stands.
        func markConcreteGenerators(in perType: inout [String: TypeAggregate]) {
            for name in perType.keys where generics.hasConcreteGenerator(name) {
                perType[name]?.hasUserGen = true
                perType[name]?.hasConcreteGenerator = true
            }
        }
    }

    /// Types for which a suite would not compile.
    ///
    /// Most of them the generated file could not name even with `@testable import`.
    ///
    /// `@testable` promotes `internal` to public-within-the-test-module, which
    /// is why the emitter uses it and why `internal` types stay in the output.
    /// It does nothing for `private` / `fileprivate`, whose visibility is
    /// scoped to a declaration or a file rather than a module — a suite saying
    /// `for: Thing.self` would not compile. They are dropped and reported.
    ///
    /// **Extension-only types are deliberately kept.** A type seen only through
    /// `extension Foo: Equatable` has no primary decl here, so its level reads
    /// `.implicit` — the right answer, because the declaration lives in another
    /// module and is public enough to extend.
    ///
    /// Known limitation: nesting is not modelled. A `public struct Inner`
    /// declared inside a `private struct Outer` is unnameable too, and reads as
    /// `.public` here. The scanner records nested types under bare names
    /// already (see `GeneratorResolver`'s ambiguity handling), so fixing this
    /// means teaching it qualified names first.
    static func skippedTypes(
        in perType: [String: TypeAggregate],
        refinements: Refinements
    ) -> [SkippedType] {
        perType.sorted { $0.key < $1.key }.compactMap { typeName, aggregate in
            guard let reason = skipReason(for: typeName, aggregate, refinements: refinements) else { return nil }
            let checks = checks(for: typeName, aggregate, refinements: refinements)
            return SkippedType(typeName: typeName, reason: reason, declared: checks.written.union(checks.leftOut))
        }
    }

    /// `nil` when a suite for this type would compile.
    static func skipReason(
        for typeName: String,
        _ aggregate: TypeAggregate,
        refinements: Refinements
    ) -> SkippedType.Reason? {
        if !aggregate.accessLevel.isCallable(from: .separateFile) {
            return .notNameable(aggregate.accessLevel)
        }
        // A foreign type is reachable only through a plain `import`. `@testable`
        // is emitted for the scanned target alone — across a package boundary it
        // is unreliable and, for a dependency built without testability, simply
        // absent — so `internal` in someone else's module is out of reach
        // however the imports are written. Without this the module-provenance
        // work would trade one uncompilable emission for another.
        // A `package` type that the target extends is in the target's own package,
        // and so is the test target (issue #128).
        if let module = aggregate.declaringModule, !DependencyInterface.isPublic(aggregate.accessLevel) {
            return .foreignNonPublic(module)
        }
        let checks = checks(for: typeName, aggregate, refinements: refinements)
        let hasChecks = !checks.written.isEmpty || !checks.leftOut.isEmpty
        if hasChecks, !aggregate.possibleModules.isEmpty { return .ambiguous(aggregate.possibleModules) }
        // Before the other reasons, because adding a conformance doesn't help.
        if hasChecks, !aggregate.hasConcreteGenerator, let open = refinements.generics.openPart(of: typeName) {
            return .generic(open)
        }
        if requiresExplicitSendable(aggregate),
           !declaresSendable(aggregate, refinements.sendable) {
            return .notSendable
        }
        // One with a `gen()` keeps its checks: a test target in Swift 5 mode
        // compiles them.
        if hasChecks, aggregate.typeKind == .class, !requiresExplicitSendable(aggregate), !aggregate.hasUserGen,
           !refinements.equatable.mayBeSendable(typeName) {
            return .classNotSendable
        }
        if checks.written.isEmpty, !checks.leftOut.isEmpty {
            return .notEquatable(checks.leftOut)
        }
        return nil
    }

    /// The checks a type gets, and those it would get if it were `Equatable`.
    static func checks(
        for typeName: String,
        _ aggregate: TypeAggregate,
        refinements: Refinements
    ) -> (written: Set<KnownProtocol>, leftOut: Set<KnownProtocol>) {
        let found = KnownProtocol.mostSpecific(
            in: KnownProtocol.set(from: aggregate.inheritedNames).subtracting(KnownProtocol.unemittable)
        )
        guard !found.isDisjoint(with: KnownProtocol.needEquatableBesides),
              !refinements.equatable.mayBeEquatable(typeName) else { return (found, []) }
        return (
            found.subtracting(KnownProtocol.needEquatableBesides),
            found.intersection(KnownProtocol.needEquatableBesides)
        )
    }

    /// **Swift infers `Sendable` for non-public types only.** Every
    /// `check<Protocol>PropertyLaws` entry point is constrained
    /// `Value: … & Sendable`, so a `public struct Point: Hashable` with no
    /// explicit conformance fails to type-check at the call site — *"type
    /// 'PublicPoint' does not conform to the 'Sendable' protocol"*.
    ///
    /// This was invisible until `@testable import` landed: while the generated
    /// file named no types at all, nothing got far enough to be rejected for
    /// this. It showed up on the first suite that actually compiled.
    ///
    /// Verified against the compiler on 2026-08-08 with a two-target package:
    /// a `public struct` fails the cross-module `Sendable` requirement and a
    /// `package struct` satisfies it, so the rule stops at `public` / `open`.
    static func requiresExplicitSendable(_ aggregate: TypeAggregate) -> Bool {
        aggregate.accessLevel == .public || aggregate.accessLevel == .open
    }

    /// Matched against the aggregated inheritance clauses — primary decl and
    /// every non-conditional extension, which is where a retroactive
    /// `extension Foo: Sendable {}` lands — using the module's set of
    /// `Sendable`-refining protocols rather than the literal string.
    ///
    /// **The literal-string version was measured wrong at scale.** On
    /// swift-syntax it skipped **673 types in one module**, every one a false
    /// positive: `SyntaxProtocol` refines `Sendable` and every node is declared
    /// `: SyntaxProtocol, SyntaxHashable`, never naming `Sendable` itself. See
    /// `SendableProtocols` for the fixed point that replaced it.
    ///
    /// **An actor is always `Sendable`**, whatever its inheritance clause says,
    /// so it never reaches the protocol match.
    ///
    /// **Residual false positive**, much smaller: a protocol that refines
    /// `Sendable` in a module whose sources the scan was not given, such as an
    /// SDK framework other than Foundation or a binary target. (The standard
    /// library's and Foundation's are seeded, and the plugin passes SwiftPM
    /// dependencies' sources as context; see `SendableProtocols`.) Such a type is reported
    /// as skipped when its suite would have compiled. That direction costs
    /// coverage; the other emits a file that doesn't build, taking the whole
    /// test target with it.
    static func declaresSendable(
        _ aggregate: TypeAggregate,
        _ sendableProtocols: Set<String>
    ) -> Bool {
        aggregate.typeKind == .actor || SendableProtocols.satisfiesSendable(
            inheritedNames: aggregate.inheritedNames, refining: sendableProtocols
        )
    }
}
