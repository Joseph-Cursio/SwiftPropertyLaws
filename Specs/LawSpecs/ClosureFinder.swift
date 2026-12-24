import SwiftSyntax

/// Collects the outermost trailing closures of a file.
final class ClosureFinder: SyntaxVisitor {
    private(set) var bodies: [Int: [String]] = [:]
    private let converter: SourceLocationConverter

    init(converter: SourceLocationConverter) {
        self.converter = converter
        super.init(viewMode: .sourceAccurate)
    }

    override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
        guard let closure = node.trailingClosure else {
            return .visitChildren
        }
        let start = converter.location(for: node.positionAfterSkippingLeadingTrivia).line
        let body = closure.statements
        let indent = converter.location(for: body.positionAfterSkippingLeadingTrivia).column - 1
        bodies[start] = CodeText.lines(of: body.trimmedDescription).enumerated().map { index, line in
            // The first line has lost its indentation already.
            index == 0 ? line : String(line.dropFirst(min(indent, line.prefix { $0 == " " }.count)))
        }
        return .skipChildren
    }
}
