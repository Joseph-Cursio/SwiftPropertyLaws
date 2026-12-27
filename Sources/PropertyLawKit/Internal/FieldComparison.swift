/// One field of a value before and after a round trip, compared for
/// `.partial(fields:)` and for the near-misses (issue #181).
///
/// The fields arrive without their type, since key paths and `Mirror` give
/// `Any`. A field that is `Equatable` is compared with its own `==`. Text alone
/// misses a loss that isn't printed (a `Date` prints whole seconds) and reports
/// an unchanged `Set`, which prints in any order.
struct FieldComparison {
    private enum Equality {
        case equal, unequal, noneInCommon
    }

    let original: Any
    let restored: Any

    /// Text decides for a field without an `==`, and for one that holds a NaN:
    /// `==` would call that lost when nothing was.
    var isSame: Bool {
        switch Self.equality(original, restored) {
        case .equal:
            return true

        case .unequal:
            return printsTheSame && Self.holdsAPartUnequalToItself(original)

        case .noneInCommon:
            return printsTheSame
        }
    }

    private var printsTheSame: Bool {
        String(describing: original) == String(describing: restored)
    }

    /// Both directions are tried, because a subclass can be compared as its
    /// superclass but not the reverse.
    private static func equality(_ lhs: Any, _ rhs: Any) -> Equality {
        guard let field = lhs as? any Equatable else { return .noneInCommon }
        let forwards = equality(of: field, to: rhs)
        guard forwards == .noneInCommon, let other = rhs as? any Equatable else { return forwards }
        return equality(of: other, to: lhs)
    }

    private static func equality<Field: Equatable>(of field: Field, to other: Any) -> Equality {
        guard let typed = other as? Field else { return .noneInCommon }
        return field == typed ? .equal : .unequal
    }

    /// Whether `value` is or holds something that isn't equal to itself, such as a NaN.
    static func holdsAPartUnequalToItself(_ value: Any) -> Bool {
        var seen: Set<ObjectIdentifier> = []
        return holdsAPartUnequalToItself(value, seen: &seen)
    }

    /// Looks inside, because an array that holds a NaN is equal to itself:
    /// `==` doesn't compare the elements when both sides share their storage.
    /// Objects can hold each other in a circle, so each is looked into once.
    private static func holdsAPartUnequalToItself(_ value: Any, seen: inout Set<ObjectIdentifier>) -> Bool {
        if equality(value, value) == .unequal { return true }
        if type(of: value) is AnyClass, !seen.insert(ObjectIdentifier(value as AnyObject)).inserted {
            return false
        }
        var level: Mirror? = Mirror(reflecting: value)
        while let mirror = level {
            if mirror.children.contains(where: { holdsAPartUnequalToItself($0.value, seen: &seen) }) { return true }
            level = mirror.superclassMirror
        }
        return false
    }

    /// Both texts, for a field that is not the same. When the texts match, they
    /// don't show the reader any difference, so this says that there is one.
    func difference(separator: String) -> String {
        let texts = "\"\(original)\"\(separator)\"\(restored)\""
        return printsTheSame ? texts + " (they print the same, but are not equal)" : texts
    }
}
