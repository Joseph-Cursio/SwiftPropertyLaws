import SwiftParser
import SwiftSyntax

/// The names generated code uses to make values, and those it declares.
final class GeneratorNames: SyntaxVisitor {
    /// The functions called by their bare name.
    private(set) var called: Set<String> = []
    /// The functions declared.
    private(set) var declared: Set<String> = []
    /// The variables used by their bare name. A closure's `$0` isn't one.
    private(set) var variables: Set<String> = []

    init(in source: String) {
        super.init(viewMode: .sourceAccurate)
        walk(Parser.parse(source: source))
    }

    override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
        declared.insert(node.name.text)
        return .visitChildren
    }

    /// Leaves out what the file needn't declare: an initializer, whose name starts with a capital, `zip`, and the law
    /// checks themselves.
    override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
        if let name = node.calledExpression.as(DeclReferenceExprSyntax.self)?.baseName.text,
           name.first?.isUppercase == false, name != "zip", !name.hasPrefix("check") {
            called.insert(name)
        }
        return .visitChildren
    }

    override func visit(_ node: DeclReferenceExprSyntax) -> SyntaxVisitorContinueKind {
        let name = node.baseName.text
        let isMember = node.parent?.as(MemberAccessExprSyntax.self)?.declName.id == node.id
        let isCalled = node.parent?.as(FunctionCallExprSyntax.self)?.calledExpression.id == node.id
        if !isMember, !isCalled, name.first?.isUppercase == false, !name.hasPrefix("$") {
            variables.insert(name)
        }
        return .visitChildren
    }
}
