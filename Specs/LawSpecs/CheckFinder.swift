import Foundation
import SwiftSyntax

/// Finds the calls to law checks in some Swift source.
final class CheckFinder: SyntaxVisitor {
    private(set) var tests: [GeneratedTest] = []

    override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
        let name = node.calledExpression.trimmedDescription
        guard name.hasPrefix("check"), name.hasSuffix("PropertyLaws") else {
            return .visitChildren
        }
        tests.append(GeneratedTest(
            type: String((argument("for", of: node) ?? "").dropLast(".self".count)),
            check: String(name.dropFirst("check".count).dropLast("PropertyLaws".count)),
            generator: Self.onOneLine(argument("using", of: node) ?? "")
        ))
        return .skipChildren
    }

    private func argument(_ label: String, of call: FunctionCallExprSyntax) -> String? {
        call.arguments.first { $0.label?.text == label }?.expression.trimmedDescription
    }

    /// An expression laid out over several lines, as it would be written on one.
    private static func onOneLine(_ expression: String) -> String {
        expression.split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .reduce(into: "") { line, next in
                let isTight = line.isEmpty || line.hasSuffix("(") || next.hasPrefix(")") || next.hasPrefix(".")
                line += (isTight ? "" : " ") + next
            }
    }
}
