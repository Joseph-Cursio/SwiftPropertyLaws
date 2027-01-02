import PropertyLawCore
import PropertyLawSyntaxSupport
import SwiftSyntax

/// A type, protocol or typealias at the top level of a file.
struct TopLevelName {
    let name: String
    let access: AccessLevel
    /// Inside `#if`. It may not be compiled at all.
    let isConditional: Bool

    /// Whether the rest of its module sees it.
    var isOwn: Bool { access != .private && access != .fileprivate }
    var isPublic: Bool { DependencyInterface.isPublic(access) }

    static func all(in tree: SourceFileSyntax) -> [Self] {
        let certain = Set(tree.statements.map { Syntax($0.item).id })
        return statements(in: tree.statements).compactMap { statement in
            guard let named = statement.asProtocol(NamedDeclSyntax.self),
                  let modifiers = statement.asProtocol(WithModifiersSyntax.self)?.modifiers,
                  !statement.is(FunctionDeclSyntax.self), !statement.is(MacroDeclSyntax.self) else { return nil }
            return Self(
                name: ConformanceInspector.name(of: named.name),
                access: MemberBlockInspector.accessLevel(of: modifiers),
                isConditional: !certain.contains(statement.id)
            )
        }
    }

    /// The top-level statements, and those inside `#if`.
    static func statements(in list: CodeBlockItemListSyntax) -> [Syntax] {
        list.flatMap { item -> [Syntax] in
            guard let condition = item.item.as(IfConfigDeclSyntax.self) else { return [Syntax(item.item)] }
            return condition.clauses.flatMap { clause -> [Syntax] in
                guard case .statements(let inner)? = clause.elements else { return [] }
                return statements(in: inner)
            }
        }
    }
}
