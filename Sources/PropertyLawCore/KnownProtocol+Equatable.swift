/// Which checks need `Equatable`, and what is known to bring it or not. Shared
/// by the macro and the discovery plugin.
package extension KnownProtocol {

    /// The checks that compare whole values though their protocol doesn't refine
    /// `Equatable`. A call of one for a type that isn't `Equatable` doesn't
    /// compile. The kit's own algebraic protocols are here because their laws
    /// say that two results are equal.
    static let needEquatableBesides: Set<Self> = [
        .codable, .rawRepresentable, .losslessStringConvertible,
        .semigroup, .monoid, .commutativeMonoid, .group, .semilattice, .ring,
    ]

    /// Names in an inheritance clause that are known not to bring `Equatable`:
    /// protocols of the standard library and Foundation, read from the macOS
    /// SDK's `.swiftinterface` files, and the kit's algebraic ones.
    ///
    /// Any other name may bring it, and then the check stays. So a name missing
    /// here costs a test that doesn't compile, and one that is here by mistake
    /// costs a check that does.
    static let namesWithoutEquatable: Set<String> = [
        "Any", "AnyObject", "Actor", "AsyncIteratorProtocol", "AsyncSequence", "BidirectionalCollection",
        "BitwiseCopyable", "CVarArg", "CaseIterable", "Clock", "Codable", "CodingKey", "CodingKeyRepresentable",
        "Collection", "ContiguousBytes", "Copyable", "CustomDebugStringConvertible", "CustomLeafReflectable",
        "CustomLocalizedStringResourceConvertible", "CustomNSError", "CustomPlaygroundDisplayConvertible",
        "CustomReflectable", "CustomStringConvertible", "DataProtocol", "Decodable", "DecodableWithConfiguration",
        "Decoder", "Encodable", "EncodableWithConfiguration", "Encoder", "Error", "Escapable", "Executor",
        "ExpressibleByArrayLiteral", "ExpressibleByBooleanLiteral", "ExpressibleByDictionaryLiteral",
        "ExpressibleByExtendedGraphemeClusterLiteral", "ExpressibleByFloatLiteral", "ExpressibleByIntegerLiteral",
        "ExpressibleByNilLiteral", "ExpressibleByStringInterpolation", "ExpressibleByStringLiteral",
        "ExpressibleByUnicodeScalarLiteral", "Identifiable", "IteratorProtocol", "LazyCollectionProtocol",
        "LazySequenceProtocol", "LocalizedError", "LosslessStringConvertible", "MutableCollection",
        "MutableDataProtocol", "Observable", "ObservableObject", "RandomAccessCollection",
        "RandomNumberGenerator", "RangeExpression", "RangeReplaceableCollection", "RawRepresentable",
        "RecoverableError", "Sendable", "SendableMetatype", "Sequence", "TextOutputStream",
        "TextOutputStreamable", "UnsafeSendable",
        "CommutativeMonoid", "Group", "Monoid", "Ring", "Semigroup", "Semilattice",
    ]

    /// Whether `name`, as an inheritance clause writes it, is one of
    /// `namesWithoutEquatable`, alone or after the module it comes from.
    static func isKnownToLackEquatable(_ name: String) -> Bool {
        isKnown(name, in: namesWithoutEquatable)
    }

    /// Whether `name` is one of `names`, alone or after a module that has such
    /// names.
    static func isKnown(_ name: String, in names: Set<String>) -> Bool {
        let parts = name.split(separator: ".").map(String.init)
        guard let last = parts.last, names.contains(last) else { return false }
        return parts.count == 1 || (parts.count == 2 && modulesOfKnownNames.contains(parts[0]))
    }

    private static let modulesOfKnownNames: Set<String> = [
        "Swift", "_Concurrency", "Combine", "Foundation", "ObjectiveC", "Observation", "PropertyLawKit",
    ]
}
