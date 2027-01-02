import PropertyLawCore
import PropertyLawSyntaxSupport
import SwiftDiagnostics
import SwiftSyntax
import SwiftSyntaxMacros

/// `@PropertyLawSuite` peer macro implementation.
///
/// Given a type declaration, reads its inheritance clause, filters down to
/// the most-specific recognized stdlib conformances (PRD §4.3 inheritance
/// rule), derives a generator via `DerivationStrategist` (PRD §5.7), and
/// emits a peer struct of `@Test func` methods — one per surviving
/// conformance, calling the corresponding `checkXxxPropertyLaws(...)`
/// against the derived (or user-provided) generator.
///
/// `IteratorProtocol`-only conformers receive no emit because the kit's
/// `checkIteratorProtocolPropertyLaws` is parameterized over a host `Sequence`.
public struct PropertyLawSuiteMacro: PeerMacro {

    public static func expansion(
        of _: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        guard let target = TargetDecl(declaration: declaration) else {
            context.diagnose(Diagnostic(
                node: declaration,
                message: PropertyLawDiagnostic.nonTypeDecl(macro: "PropertyLawSuite")
            ))
            return []
        }
        let inheritedNames = inheritedTypeNames(of: target.inheritanceClause)
        let emitSet = KnownProtocol.mostSpecific(
            in: KnownProtocol.set(from: inheritedNames).subtracting(KnownProtocol.unemittable)
        )
        if emitSet.isEmpty {
            context.diagnose(Diagnostic(node: declaration, message: PropertyLawDiagnostic.noKnownConformance))
            return []
        }
        guard GenericTypeCheck.passes(
            declaration, named: target.name, in: context, hasConcreteGenerator: target.hasConcreteGenerator
        ) else { return [] }
        let unsupported = stableOrder(emitSet.intersection(KnownProtocol.needEquatableBesides))
        if !unsupported.isEmpty, !target.mayBeEquatable {
            context.diagnose(Diagnostic(
                node: declaration,
                message: PropertyLawDiagnostic.notEquatable(
                    typeName: target.name, protocols: unsupported.map(\.declarationName)
                )
            ))
        }
        let shape = TypeShape(
            name: target.name,
            kind: target.kind,
            inheritedTypes: inheritedNames,
            hasUserGen: target.hasUserGen,
            storedMembers: target.storedMembers,
            hasUserInit: target.hasUserInit,
            initializers: target.initializers,
            enumCases: target.enumCases
        )
        // `.sameFile`: a peer macro's expansion is attributed to the file the
        // decoratee lives in, so a `fileprivate` stored property's synthesized
        // memberwise init is in reach here even though it isn't for the
        // discovery plugin's separate test file. `EndToEndTests` compiles a
        // `fileprivate`-member type through this path as the proof.
        let strategy = DerivationStrategist.strategy(
            for: shape,
            emissionSite: .sameFile,
            integers: .boundedInTypesThatAdd
        )
        warnAboutInputs(of: declaration, from: strategy, in: context)
        return [emitPeerSuite(typeName: target.name, conformances: emitSet, strategy: strategy)]
    }

    /// Warns when nothing can make the values for the test, or when the test
    /// can't take them because their class isn't `Sendable`. The reason why
    /// such a class gets no generator says so itself.
    private static func warnAboutInputs(
        of declaration: some DeclSyntaxProtocol,
        from strategy: DerivationStrategy,
        in context: some MacroExpansionContext
    ) {
        guard case .todo(let reason) = strategy else {
            SendableCheck.warn(about: declaration, in: context)
            return
        }
        context.diagnose(Diagnostic(
            node: declaration,
            message: PropertyLawDiagnostic.cannotDeriveGenerator(reason: reason)
        ))
    }

    /// One of the four type-decl shapes a peer macro can attach to. Bundles
    /// the type name + inheritance clause + member-block info so the rest
    /// of the expansion is kind-agnostic.
    struct TargetDecl {
        let name: String
        let kind: TypeShape.Kind
        let inheritanceClause: InheritanceClauseSyntax?
        let hasUserGen: Bool
        let storedMembers: [StoredMember]
        let hasUserInit: Bool
        let initializers: [InitializerSignature]
        let enumCases: [EnumCase]
        /// Whether the type is generic and its `gen()` says what the parameters
        /// are, so that a test can name it after all.
        let hasConcreteGenerator: Bool
        /// `false` only if every name in the clause is known not to bring
        /// `Equatable`. An extension may still add it.
        let mayBeEquatable: Bool

        init?(declaration: some DeclSyntaxProtocol) {
            if let decl = declaration.as(StructDeclSyntax.self) {
                self = Self(
                    declaration: decl,
                    name: decl.name.text,
                    kind: .struct
                )
                return
            }
            if let decl = declaration.as(ClassDeclSyntax.self) {
                self = Self(
                    declaration: decl,
                    name: decl.name.text,
                    kind: .class
                )
                return
            }
            if let decl = declaration.as(EnumDeclSyntax.self) {
                self = Self(
                    declaration: decl,
                    name: decl.name.text,
                    kind: .enum
                )
                return
            }
            if let decl = declaration.as(ActorDeclSyntax.self) {
                self = Self(
                    declaration: decl,
                    name: decl.name.text,
                    kind: .actor
                )
                return
            }
            return nil
        }

        init(declaration: some DeclGroupSyntax, name: String, kind: TypeShape.Kind) {
            let memberBlock = declaration.memberBlock
            self.name = name
            self.kind = kind
            self.inheritanceClause = declaration.inheritanceClause
            self.hasUserGen = Self.hasGenMethod(in: memberBlock)
            self.storedMembers = MemberBlockInspector.storedMembers(in: memberBlock)
            self.hasUserInit = MemberBlockInspector.hasUserInit(in: memberBlock)
            self.initializers = MemberBlockInspector.initializers(in: memberBlock)
            self.enumCases = MemberBlockInspector.enumCases(in: memberBlock)
            self.hasConcreteGenerator = !GenericParameters.names(of: declaration).isEmpty
                && GenericParameters.haveConcreteGenerator(in: memberBlock, areFixedAround: false)
            self.mayBeEquatable = ConformanceInspector.isEquatableByItself(declaration)
                || ConformanceInspector.mayHideSomething(declaration)
                || !ConformanceInspector.names(in: declaration.inheritanceClause)
                    .allSatisfy(KnownProtocol.isKnownToLackEquatable)
        }

        /// Scans the type's primary declaration body for a static `gen()`
        /// method. Misses extension-defined `gen()` (the macro can't see
        /// siblings) — users who want to override a derivable type's
        /// auto-generator must put `gen()` in the type's primary body.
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
    }

    private static func inheritedTypeNames(of clause: InheritanceClauseSyntax?) -> [String] {
        guard let clause else { return [] }
        return clause.inheritedTypes.compactMap(\.type.trimmedDescription)
    }

    private static func emitPeerSuite(
        typeName: String,
        conformances: Set<KnownProtocol>,
        strategy: DerivationStrategy
    ) -> DeclSyntax {
        let generatorExpr = GeneratorExpressionEmitter.expression(
            typeName: typeName,
            strategy: strategy
        )
        let testMethods = stableOrder(conformances)
            .map { conformance in
                emitTest(conformance: conformance, typeName: typeName, generatorExpr: generatorExpr)
            }
            .joined(separator: "\n\n    ")
        return """
            struct \(raw: typeName)PropertyLawTests {
                \(raw: testMethods)
            }
            """
    }

    /// Stable iteration order so the emit is deterministic across runs —
    /// the user reads a diff of generated tests, not a re-shuffle.
    private static func stableOrder(_ protocols: Set<KnownProtocol>) -> [KnownProtocol] {
        KnownProtocol.allCases.filter { protocols.contains($0) }
    }

    private static func emitTest(
        conformance: KnownProtocol,
        typeName: String,
        generatorExpr: String
    ) -> String {
        let lines = PropertyLawTestStub.lines(
            conformance: conformance,
            typeName: typeName,
            generatorExpr: generatorExpr
        )
        // The @Suite template (`emitPeerSuite`) supplies the leading indent
        // for the method's first line, so strip the shared stub's 4-space
        // base indent there; the remaining lines keep their indentation.
        let adjusted = lines.enumerated().map { index, line in
            index == 0 ? String(line.drop { $0 == " " }) : line
        }
        return adjusted.joined(separator: "\n")
    }
}
