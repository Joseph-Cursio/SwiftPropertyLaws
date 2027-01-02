import PropertyLawSyntaxSupport
import SwiftSyntax

/// Collects what every declaration says it inherits, also where the scan passes
/// over it: inside `#if`, and in extensions with a `where` clause.
final class ConformanceClauses: SyntaxVisitor {

    /// Whose file a declaration is in.
    enum Origin: Hashable {
        case target
        /// `nil` if the caller didn't say which module the file belongs to.
        case dependency(module: String?)
    }

    /// Where a name is written.
    struct Place: Hashable {
        let origin: Origin
        /// The index of its file in `imports`.
        let file: Int
        /// The full name of the type around it, and "" at the top level.
        let enclosing: String
    }

    /// A protocol, type, typealias or extension.
    struct Declaration {
        /// Such as `Order.Line`. For an extension, the name it is written with.
        let name: String
        let place: Place
        let inherited: [String]
        /// Swift makes the type `Equatable` by itself, or something that the
        /// declaration doesn't show may do so.
        let mayBeEquatableAnyway: Bool
        let kind: Kind
        /// Whether another module may be able to use it.
        let isPublic: Bool
        /// Not inside `#if`, and neither it nor a type around it is private or can
        /// be used by some modules only. Then its name always means it, wherever it
        /// can be seen.
        let isAlwaysThere: Bool
        /// Inside `#if`.
        let isConditional: Bool
        /// May be `Sendable` though nothing it inherits is, because it is on a
        /// global actor or has an attribute that nobody knows.
        var mayBeSendableAnyway = false
        /// Such as `Key` and `Value`. Empty for a type that isn't generic.
        var genericParameters: [String] = []
        /// What the extensions around it say their type's parameters are.
        var sameTypes: [GenericParameters.SameType] = []
    }

    /// What a file imports.
    struct Imports {
        /// Whole modules, and none that is imported only inside `#if`.
        var modules: Set<String> = []
        /// The modules that a single name is imported from, as in
        /// `import class Foundation.Operation`. That one comes before the name in
        /// any other module. `nil` stands for an import inside `#if`.
        var names: [String: Set<String?>] = [:]
    }

    enum Kind {
        case protocolOrClass, `typealias`
        /// A struct, an enum, an actor or an extension. None can stand in an
        /// inheritance clause.
        case other
    }

    private(set) var declarations: [Declaration] = []
    private(set) var extensions: [Declaration] = []
    /// What a typealias may stand for, by name, wherever it was declared. Only
    /// the last part of each name is kept.
    private(set) var aliases: [String: Set<String>] = [:]
    /// By file.
    private(set) var imports: [Imports] = []
    /// The names of the types with a `gen()` that fixes their generic
    /// parameters.
    private(set) var concreteGenerators: Set<String> = []

    private var origin: Origin
    private var enclosing: [Enclosing] = []
    private var conditions = 0

    /// A type or extension around the current node.
    private struct Enclosing {
        let name: String
        /// `public extension` makes what is in it public.
        let isPublicExtension: Bool
        /// A macro may add attributes, and so other macros, to the types inside.
        let hasUnknownAttribute: Bool
        let isAlwaysThere: Bool
        var sameTypes: [GenericParameters.SameType] = []
    }

    init(files: [(tree: SourceFileSyntax, origin: Origin)]) {
        origin = .target
        super.init(viewMode: .sourceAccurate)
        for file in files {
            origin = file.origin
            imports.append(Imports())
            walk(file.tree)
        }
    }

    override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind { enter(node, node.name) }
    override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind { enter(node, node.name) }
    override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind { enter(node, node.name) }
    override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
        enter(node, node.name, as: .protocolOrClass)
    }
    override func visit(_ node: ProtocolDeclSyntax) -> SyntaxVisitorContinueKind {
        enter(node, node.name, as: .protocolOrClass, adding: requirementsOnSelf(in: node.genericWhereClause))
    }
    override func visit(_ node: ExtensionDeclSyntax) -> SyntaxVisitorContinueKind {
        let name = ConformanceInspector.names(in: node.extendedType).joined(separator: "&")
        extensions.append(declaration(node, named: name, as: .other, adding: []))
        let sameTypes = GenericParameters.sameTypes(in: node.genericWhereClause)
        let isOfConcreteType = !sameTypes.isEmpty || node.extendedType.trimmedDescription.contains("<")
        if GenericParameters.haveConcreteGenerator(in: node.memberBlock, areFixedAround: isOfConcreteType) {
            concreteGenerators.insert(name)
        }
        enclosing.append(Enclosing(
            name: name,
            isPublicExtension: isPublic(node.modifiers),
            hasUnknownAttribute: ConformanceInspector.hasUnknownAttribute(node),
            isAlwaysThere: isAlwaysThere(node.modifiers, node.attributes),
            sameTypes: sameTypes
        ))
        return .visitChildren
    }

    override func visitPost(_: StructDeclSyntax) { enclosing.removeLast() }
    override func visitPost(_: EnumDeclSyntax) { enclosing.removeLast() }
    override func visitPost(_: ActorDeclSyntax) { enclosing.removeLast() }
    override func visitPost(_: ClassDeclSyntax) { enclosing.removeLast() }
    override func visitPost(_: ProtocolDeclSyntax) { enclosing.removeLast() }
    override func visitPost(_: ExtensionDeclSyntax) { enclosing.removeLast() }

    override func visit(_ node: TypeAliasDeclSyntax) -> SyntaxVisitorContinueKind {
        let names = ConformanceInspector.names(in: node.initializer.value)
        let name = ConformanceInspector.name(of: node.name)
        aliases[name, default: []].formUnion(names.map(EquatableSources.lastPart(of:)))
        declarations.append(Declaration(
            name: fullName(name),
            place: place,
            inherited: names,
            mayBeEquatableAnyway: false,
            kind: .typealias,
            isPublic: isPublic(node.modifiers),
            isAlwaysThere: isAlwaysThere(node.modifiers, node.attributes),
            isConditional: conditions > 0
        ))
        return .skipChildren
    }

    override func visit(_ node: ImportDeclSyntax) -> SyntaxVisitorContinueKind {
        guard let module = node.path.first?.name, let last = node.path.last?.name else { return .skipChildren }
        let name = conditions == 0 ? ConformanceInspector.name(of: module) : nil
        if node.importKindSpecifier != nil {
            imports[imports.count - 1].names[ConformanceInspector.name(of: last), default: []].insert(name)
        } else if let name {
            imports[imports.count - 1].modules.insert(name)
        }
        return .skipChildren
    }

    override func visit(_: IfConfigDeclSyntax) -> SyntaxVisitorContinueKind {
        conditions += 1
        return .visitChildren
    }
    override func visitPost(_: IfConfigDeclSyntax) { conditions -= 1 }

    // A type inside a function can't be named outside it.
    override func visit(_: FunctionDeclSyntax) -> SyntaxVisitorContinueKind { .skipChildren }
    override func visit(_: InitializerDeclSyntax) -> SyntaxVisitorContinueKind { .skipChildren }
    override func visit(_: SubscriptDeclSyntax) -> SyntaxVisitorContinueKind { .skipChildren }
    override func visit(_: VariableDeclSyntax) -> SyntaxVisitorContinueKind { .skipChildren }

    private func enter(
        _ node: some DeclGroupSyntax,
        _ token: TokenSyntax,
        as kind: Kind = .other,
        adding more: [String] = []
    ) -> SyntaxVisitorContinueKind {
        let name = ConformanceInspector.name(of: token)
        declarations.append(declaration(node, named: fullName(name), as: kind, adding: more))
        if GenericParameters.haveConcreteGenerator(in: node.memberBlock, areFixedAround: false) {
            concreteGenerators.insert(fullName(name))
        }
        enclosing.append(Enclosing(
            name: name,
            isPublicExtension: false,
            hasUnknownAttribute: ConformanceInspector.hasUnknownAttribute(node),
            isAlwaysThere: isAlwaysThere(node.modifiers, node.attributes)
        ))
        return .visitChildren
    }

    private func declaration(
        _ node: some DeclGroupSyntax,
        named name: String,
        as kind: Kind,
        adding more: [String]
    ) -> Declaration {
        Declaration(
            name: name,
            place: place,
            inherited: ConformanceInspector.names(in: node.inheritanceClause) + more,
            mayBeEquatableAnyway: ConformanceInspector.isEquatableByItself(node)
                || ConformanceInspector.mayHideSomething(node)
                || enclosing.contains(where: \.hasUnknownAttribute),
            kind: kind,
            isPublic: isPublic(node.modifiers),
            isAlwaysThere: isAlwaysThere(node.modifiers, node.attributes),
            isConditional: conditions > 0,
            mayBeSendableAnyway: ConformanceInspector.hasUnknownAttribute(node)
                || (!node.is(ExtensionDeclSyntax.self) && ConformanceInspector.isOnMainActor(node))
                || enclosing.contains(where: \.hasUnknownAttribute),
            genericParameters: GenericParameters.names(of: node),
            sameTypes: enclosing.flatMap(\.sameTypes)
        )
    }

    private var place: Place {
        Place(origin: origin, file: imports.count - 1, enclosing: enclosing.map(\.name).joined(separator: "."))
    }

    private func fullName(_ name: String) -> String {
        (enclosing.map(\.name) + [name]).joined(separator: ".")
    }

    private func isAlwaysThere(_ modifiers: DeclModifierListSyntax, _ attributes: AttributeListSyntax) -> Bool {
        let access = MemberBlockInspector.accessLevel(of: modifiers)
        return conditions == 0 && access != .private && access != .fileprivate
            && (origin == .target || (access != .package && !isForSomeModulesOnly(attributes)))
            && enclosing.last?.isAlwaysThere != false
    }

    /// `@_spi(Testing)` or `@available(*, unavailable)`.
    private func isForSomeModulesOnly(_ attributes: AttributeListSyntax) -> Bool {
        let text = attributes.trimmedDescription
        return text.contains("@_spi") || text.contains("unavailable")
    }

    private func isPublic(_ modifiers: DeclModifierListSyntax) -> Bool {
        let access = MemberBlockInspector.accessLevel(of: modifiers)
        return [.public, .open, .package].contains(access)
            || (access == .implicit && enclosing.last?.isPublicExtension == true)
    }

    /// `protocol Entity where Self: Equatable` says the same as
    /// `protocol Entity: Equatable`.
    private func requirementsOnSelf(in clause: GenericWhereClauseSyntax?) -> [String] {
        (clause?.requirements ?? []).flatMap { item -> [String] in
            guard let requirement = item.requirement.as(ConformanceRequirementSyntax.self),
                  ConformanceInspector.names(in: requirement.leftType) == ["Self"] else { return [] }
            return ConformanceInspector.names(in: requirement.rightType)
        }
    }
}
