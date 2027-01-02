import PropertyLawCore
import SwiftSyntax

/// The type Swift gives a property that is written without one, read from its
/// initial value alone: `Int` for `var retries = 3`.
///
/// It answers only where the value's spelling settles the type. A call such as
/// `makeToken()` or a member such as `Style.regular` could be anything, and
/// gets no answer.
enum InitialValueType {

    /// The literals that show their type. Each can be of many types.
    enum Numbers {
        case all, fractions, noNumbers
    }

    /// The type of `value`, or `nil` when its spelling doesn't show it.
    ///
    /// A property wrapper chooses the type of its value, so `numbers` isn't
    /// `.all` for a property with an attribute: in `@ScaledMetric var size = 12`
    /// the `12` is a `Double`.
    static func name(of value: ExprSyntax, trusting numbers: Numbers) -> String? {
        if value.is(IntegerLiteralExprSyntax.self) { return numbers == .all ? "Int" : nil }
        if value.is(FloatLiteralExprSyntax.self) { return numbers == .noNumbers ? nil : "Double" }
        if value.is(StringLiteralExprSyntax.self) { return "String" }
        if value.is(BooleanLiteralExprSyntax.self) { return "Bool" }
        if let signed = value.as(PrefixOperatorExprSyntax.self) {
            return signedNumber(signed, trusting: numbers)
        }
        if let parentheses = value.as(TupleExprSyntax.self) {
            guard let only = parentheses.elements.first, parentheses.elements.count == 1 else { return nil }
            return name(of: only.expression, trusting: numbers)
        }
        if let list = value.as(ArrayExprSyntax.self) {
            return common(list.elements.map(\.expression), trusting: numbers).map { "[\($0)]" }
        }
        if let dictionary = value.as(DictionaryExprSyntax.self) {
            return name(of: dictionary, trusting: numbers)
        }
        if let sequence = value.as(SequenceExprSyntax.self) {
            return name(of: Array(sequence.elements), trusting: numbers)
        }
        let unwrapped = value.as(ForceUnwrapExprSyntax.self)?.expression ?? value
        return unwrapped.as(FunctionCallExprSyntax.self).flatMap { typeCalled(by: $0.calledExpression) }
    }

    private static func signedNumber(_ value: PrefixOperatorExprSyntax, trusting numbers: Numbers) -> String? {
        guard ["-", "+", "~"].contains(value.operator.text),
              value.expression.is(IntegerLiteralExprSyntax.self) || value.expression.is(FloatLiteralExprSyntax.self)
        else { return nil }
        return name(of: value.expression, trusting: numbers)
    }

    /// `320 as CGFloat`, `60 * 60` and `1 << 20`. The parser leaves such a value
    /// as a list of its parts.
    private static func name(of parts: [ExprSyntax], trusting numbers: Numbers) -> String? {
        if let type = parts.last?.as(TypeExprSyntax.self)?.type {
            guard let cast = parts.dropLast().last?.as(UnresolvedAsExprSyntax.self),
                  cast.questionOrExclamationMark?.tokenKind != .postfixQuestionMark else { return nil }
            return type.trimmedDescription
        }
        let operators = parts.enumerated().filter { !$0.offset.isMultiple(of: 2) }.map(\.element)
        let operands = parts.enumerated().filter { $0.offset.isMultiple(of: 2) }.map(\.element)
        guard operators.allSatisfy({ part in
            part.as(BinaryOperatorExprSyntax.self).map { arithmetic.contains($0.operator.text) } ?? false
        }) else { return nil }
        let type = common(operands, trusting: numbers)
        return type == "Int" || type == "Double" ? type : nil
    }

    private static let arithmetic: Set<String> = ["+", "-", "*", "/", "%", "<<", ">>", "&", "|", "^"]

    /// `Status.open` or `Shape.circle(radius: 1)`, which may be the case of an
    /// enum. Only a scan can tell.
    static func enumCase(in value: ExprSyntax) -> StoredMember.EnumCaseName? {
        let call = value.as(FunctionCallExprSyntax.self)
        guard let member = (call?.calledExpression ?? value).as(MemberAccessExprSyntax.self),
              let base = member.base, isTypePath(base), member.declName.argumentNames == nil,
              member.declName.baseName.tokenKind != .keyword(.`init`) else { return nil }
        return StoredMember.EnumCaseName(
            type: base.trimmedDescription, name: member.declName.baseName.text, hasValues: call != nil
        )
    }

    /// Whether the type of `value` is the one that it calls by its bare name.
    static func isCall(_ value: ExprSyntax) -> Bool {
        (value.as(ForceUnwrapExprSyntax.self)?.expression ?? value).is(FunctionCallExprSyntax.self)
    }

    private static func name(of dictionary: DictionaryExprSyntax, trusting numbers: Numbers) -> String? {
        guard case .elements(let elements) = dictionary.content,
              let key = common(elements.map(\.key), trusting: numbers),
              let value = common(elements.map(\.value), trusting: numbers) else { return nil }
        return "[\(key): \(value)]"
    }

    /// The one type of all `values`. Whole numbers among fractions are `Double`.
    private static func common(_ values: [ExprSyntax], trusting numbers: Numbers) -> String? {
        let names = values.map { name(of: $0, trusting: numbers) }
        guard let known = names as? [String] else { return nil }
        let distinct = Set(known)
        return distinct == ["Int", "Double"] ? "Double" : distinct.count == 1 ? distinct.first : nil
    }

    /// The type whose initializer `callee` names: `Date` for `Date()` and
    /// `Date.init()`, `[Int]` for `[Int]()`.
    ///
    /// Swift types start with a capital and functions don't. If that is wrong
    /// for once, the name is no type's, and the property gets no generator.
    private static func typeCalled(by callee: ExprSyntax) -> String? {
        if callee.is(ArrayExprSyntax.self) || callee.is(DictionaryExprSyntax.self) {
            return callee.trimmedDescription == "[:]" ? nil : callee.trimmedDescription
        }
        if let member = callee.as(MemberAccessExprSyntax.self),
           member.declName.baseName.tokenKind == .keyword(.`init`) {
            return member.base.flatMap(typeCalled(by:))
        }
        if let generic = callee.as(GenericSpecializationExprSyntax.self) {
            return isTypePath(generic.expression) ? callee.trimmedDescription : nil
        }
        guard isTypePath(callee), !genericCollections.contains(callee.trimmedDescription) else { return nil }
        return callee.trimmedDescription
    }

    private static func isTypePath(_ expression: ExprSyntax) -> Bool {
        if let reference = expression.as(DeclReferenceExprSyntax.self) {
            return reference.argumentNames == nil && isCapitalized(reference)
        }
        guard let member = expression.as(MemberAccessExprSyntax.self), let base = member.base else { return false }
        return isTypePath(base) && isCapitalized(member.declName)
    }

    private static func isCapitalized(_ name: DeclReferenceExprSyntax) -> Bool {
        name.baseName.text.first { $0 != "`" && $0 != "_" }?.isUppercase == true
    }

    /// `Set([1, 2])` doesn't say of what.
    private static let genericCollections: Set<String> = ["Array", "ArraySlice", "Dictionary", "Optional", "Set"]
}
