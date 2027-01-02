import SwiftSyntax

/// The type Swift gives a property that is written without one, read from its
/// initial value alone: `Int` for `var retries = 3`.
///
/// It answers only where the value's spelling settles the type. A call such as
/// `makeToken()` or a member such as `Style.regular` could be anything, and
/// gets no answer.
enum InitialValueType {

    /// The type of `value`, or `nil` when its spelling doesn't show it.
    ///
    /// `trustsIntegers` is false for a property with an attribute. A property
    /// wrapper chooses the type of its value: in `@ScaledMetric var size = 12`
    /// it is `Double`, and so the `12` is no `Int`.
    static func name(of value: ExprSyntax, trustsIntegers: Bool) -> String? {
        if value.is(IntegerLiteralExprSyntax.self) { return trustsIntegers ? "Int" : nil }
        if value.is(FloatLiteralExprSyntax.self) { return "Double" }
        if value.is(StringLiteralExprSyntax.self) { return "String" }
        if value.is(BooleanLiteralExprSyntax.self) { return "Bool" }
        if let signed = value.as(PrefixOperatorExprSyntax.self) {
            return signedNumber(signed, trustsIntegers: trustsIntegers)
        }
        if let parentheses = value.as(TupleExprSyntax.self) {
            guard let only = parentheses.elements.first, parentheses.elements.count == 1 else { return nil }
            return name(of: only.expression, trustsIntegers: trustsIntegers)
        }
        if let list = value.as(ArrayExprSyntax.self) {
            return common(list.elements.map(\.expression), trustsIntegers: trustsIntegers).map { "[\($0)]" }
        }
        if let dictionary = value.as(DictionaryExprSyntax.self) {
            return name(of: dictionary, trustsIntegers: trustsIntegers)
        }
        let unwrapped = value.as(ForceUnwrapExprSyntax.self)?.expression ?? value
        return unwrapped.as(FunctionCallExprSyntax.self).flatMap { typeCalled(by: $0.calledExpression) }
    }

    private static func signedNumber(_ value: PrefixOperatorExprSyntax, trustsIntegers: Bool) -> String? {
        guard ["-", "+"].contains(value.operator.text),
              value.expression.is(IntegerLiteralExprSyntax.self) || value.expression.is(FloatLiteralExprSyntax.self)
        else { return nil }
        return name(of: value.expression, trustsIntegers: trustsIntegers)
    }

    private static func name(of dictionary: DictionaryExprSyntax, trustsIntegers: Bool) -> String? {
        guard case .elements(let elements) = dictionary.content,
              let key = common(elements.map(\.key), trustsIntegers: trustsIntegers),
              let value = common(elements.map(\.value), trustsIntegers: trustsIntegers) else { return nil }
        return "[\(key): \(value)]"
    }

    /// The one type of all `values`. Whole numbers among fractions are `Double`.
    private static func common(_ values: [ExprSyntax], trustsIntegers: Bool) -> String? {
        let names = values.map { name(of: $0, trustsIntegers: trustsIntegers) }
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
