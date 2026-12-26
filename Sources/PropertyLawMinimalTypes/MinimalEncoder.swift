/// One place in the tree being encoded. An encoder and the containers it vends share these, and a
/// nested container writes to a box its parent holds, so nothing has to be copied back.
final class EncodedBox {
    enum Content {
        /// Nothing was written. Inside another value it reads as an empty dictionary, as in
        /// `JSONEncoder`: a type with nothing to write may ask for no container, and still ask for
        /// one when it is decoded. As the whole value it is refused.
        case unwritten
        /// A null or a leaf.
        case value(MinimalCodableValue)
        case array([EncodedBox])
        case dictionary([String: EncodedBox])
    }

    var content: Content

    init(_ content: Content = .unwritten) {
        self.content = content
    }

    /// Makes this a dictionary, keeping what it holds if it is one already: a type may add to what
    /// was written before, as a subclass does to its superclass's fields.
    ///
    /// Returns whether nothing was lost: something of another kind is replaced.
    @discardableResult
    func becomeDictionary() -> Bool {
        if case .dictionary = content { return true }
        defer { content = .dictionary([:]) }
        if case .unwritten = content { return true }
        return false
    }

    /// Makes this an array, in the same way.
    @discardableResult
    func becomeArray() -> Bool {
        if case .array = content { return true }
        defer { content = .array([]) }
        if case .unwritten = content { return true }
        return false
    }

    /// Adds an item to the array this is.
    ///
    /// Here and in `store`, the box lets go of its container while it changes. Two holders would
    /// make each write copy everything written before it.
    func append(_ item: EncodedBox) {
        guard case var .array(items) = content else {
            preconditionFailure("MinimalEncoder: unkeyed container over a non-array")
        }
        content = .unwritten
        items.append(item)
        content = .array(items)
    }

    /// Sets the entry for `key` in the dictionary this is.
    func store(_ entry: EncodedBox, for key: String) {
        guard case var .dictionary(entries) = content else {
            preconditionFailure("MinimalEncoder: keyed container over a non-dictionary")
        }
        content = .unwritten
        entries[key] = entry
        content = .dictionary(entries)
    }
}

/// The key a superclass is encoded under when the type doesn't name one.
enum SuperclassKey: String, CodingKey {
    case superclass = "super"
}

final class BoxedEncoder: Encoder {
    let codingPath: [any CodingKey]
    var userInfo: [CodingUserInfoKey: Any] { [:] }
    let box: EncodedBox

    init(codingPath: [any CodingKey], box: EncodedBox = EncodedBox()) {
        self.codingPath = codingPath
        self.box = box
    }

    func container<Key: CodingKey>(keyedBy _: Key.Type) -> KeyedEncodingContainer<Key> {
        box.becomeDictionary()
        return KeyedEncodingContainer(KeyedContainer<Key>(codingPath: codingPath, box: box))
    }

    func unkeyedContainer() -> any UnkeyedEncodingContainer {
        box.becomeArray()
        return UnkeyedContainer(codingPath: codingPath, box: box)
    }

    func singleValueContainer() -> any SingleValueEncodingContainer {
        SingleValueContainer(codingPath: codingPath, box: box)
    }
}

/// Converts one primitive to its exact case. The whole point of the type lives here: the width
/// and signedness a value was encoded with survive into the tree.
enum PrimitiveEncoding {
    /// What `value` wrote, still as boxes, so that a container can add to it.
    static func content(_ value: some Encodable, codingPath: [any CodingKey]) throws -> EncodedBox.Content {
        if let leaf = value as? any MinimalLeaf { return .value(leaf.minimalValue) }
        let nested = BoxedEncoder(codingPath: codingPath)
        try value.encode(to: nested)
        return nested.box.content
    }
}

struct KeyedContainer<Key: CodingKey>: KeyedEncodingContainerProtocol {
    let codingPath: [any CodingKey]
    let box: EncodedBox

    private var entries: [String: EncodedBox] {
        guard case let .dictionary(entries) = box.content else {
            preconditionFailure("MinimalEncoder: keyed container over a non-dictionary")
        }
        return entries
    }

    /// A later write for a key replaces an earlier one, as in `JSONEncoder`: a subclass may
    /// write over what its superclass wrote.
    private func store(_ encoded: EncodedBox, for key: any CodingKey) {
        box.store(encoded, for: key.stringValue)
    }

    /// The box for a nested container: the one `key` already has, or a new one.
    private func nestedBox(for key: any CodingKey) -> EncodedBox {
        if let existing = entries[key.stringValue] { return existing }
        let nested = EncodedBox()
        store(nested, for: key)
        return nested
    }

    private func superEncoder(under key: any CodingKey) -> BoxedEncoder {
        let nested = EncodedBox()
        store(nested, for: key)
        return BoxedEncoder(codingPath: codingPath + [key], box: nested)
    }

    mutating func encodeNil(forKey key: Key) throws { store(EncodedBox(.value(.null)), for: key) }

    mutating func encode(_ value: some Encodable, forKey key: Key) throws {
        store(EncodedBox(try PrimitiveEncoding.content(value, codingPath: codingPath + [key])), for: key)
    }

    mutating func nestedContainer<NestedKey: CodingKey>(
        keyedBy _: NestedKey.Type, forKey key: Key
    ) -> KeyedEncodingContainer<NestedKey> {
        let nested = nestedBox(for: key)
        let isKept = nested.becomeDictionary()
        precondition(isKept, "MinimalEncoder: key '\(key.stringValue)' already holds something else")
        return KeyedEncodingContainer(
            KeyedContainer<NestedKey>(codingPath: codingPath + [key], box: nested)
        )
    }

    mutating func nestedUnkeyedContainer(forKey key: Key) -> any UnkeyedEncodingContainer {
        let nested = nestedBox(for: key)
        let isKept = nested.becomeArray()
        precondition(isKept, "MinimalEncoder: key '\(key.stringValue)' already holds something else")
        return UnkeyedContainer(codingPath: codingPath + [key], box: nested)
    }

    mutating func superEncoder() -> any Encoder { superEncoder(under: SuperclassKey.superclass) }
    mutating func superEncoder(forKey key: Key) -> any Encoder { superEncoder(under: key) }
}

struct UnkeyedContainer: UnkeyedEncodingContainer {
    let codingPath: [any CodingKey]
    let box: EncodedBox

    var count: Int {
        guard case let .array(items) = box.content else { return 0 }
        return items.count
    }

    /// Adds an item, and returns its box for a nested container to write to.
    @discardableResult
    private func append(_ content: EncodedBox.Content) -> EncodedBox {
        let item = EncodedBox(content)
        box.append(item)
        return item
    }

    mutating func encodeNil() throws { append(.value(.null)) }

    mutating func encode(_ value: some Encodable) throws {
        append(try PrimitiveEncoding.content(value, codingPath: codingPath))
    }

    mutating func nestedContainer<NestedKey: CodingKey>(
        keyedBy _: NestedKey.Type
    ) -> KeyedEncodingContainer<NestedKey> {
        KeyedEncodingContainer(KeyedContainer<NestedKey>(codingPath: codingPath, box: append(.dictionary([:]))))
    }

    mutating func nestedUnkeyedContainer() -> any UnkeyedEncodingContainer {
        Self(codingPath: codingPath, box: append(.array([])))
    }

    mutating func superEncoder() -> any Encoder {
        BoxedEncoder(codingPath: codingPath, box: append(.unwritten))
    }
}

struct SingleValueContainer: SingleValueEncodingContainer {
    let codingPath: [any CodingKey]
    let box: EncodedBox

    mutating func encodeNil() throws {
        try requireNothingBefore(MinimalCodableValue.null)
        box.content = .value(.null)
    }

    mutating func encode(_ value: some Encodable) throws {
        try requireNothingBefore(value)
        if let leaf = value as? any MinimalLeaf {
            box.content = .value(leaf.minimalValue)
            return
        }
        let nested = BoxedEncoder(codingPath: codingPath)
        do {
            try value.encode(to: nested)
        } catch {
            // A type may go on after this. Then what the value wrote counts, as in `JSONEncoder` from
            // swift-foundation 6.1 on, and another value can't take its place.
            box.content = nested.box.content
            throw error
        }
        box.content = nested.box.content
        // Something was written here: the value, though it wrote nothing itself.
        if case .unwritten = box.content { box.becomeDictionary() }
    }

    /// Refuses a value that would replace what the type wrote before it.
    ///
    /// `Encoder` doesn't allow one there. `JSONEncoder` stops the test run, keeps both, or drops one
    /// of them, which depends on its version and on the type of the value.
    private func requireNothingBefore(_ value: some Encodable) throws {
        if case .unwritten = box.content { return }
        throw EncodingError.invalidValue(value, EncodingError.Context(
            codingPath: codingPath,
            debugDescription: """
            A single value can't follow a container or another single value on the same encoder. \
            Encode them all in one keyed or unkeyed container instead. To put a value's own fields \
            beside others, call its encode(to:) with the encoder.
            """
        ))
    }
}

/// An `Encoder` that keeps the type distinctions Foundation's encoders erase.
///
/// Produces a ``MinimalCodableValue`` tree rather than bytes, so `Int64` and `Int` stay
/// distinguishable. Adapted in spirit from `swift-collections`' `_CollectionsTestSupport`,
/// which takes it from the standard library's `StdlibUnittest`.
public final class MinimalEncoder {

    /// Creates an encoder. Encoding goes through the static `encode(_:)`.
    public init() {
        // Stateless: encoding goes through the static `encode(_:)`.
    }

    /// Encodes `value` to a typed tree.
    ///
    /// Throws an `EncodingError` for a value that writes nothing, as `JSONEncoder` does.
    public static func encode(_ value: some Encodable) throws -> MinimalCodableValue {
        try MinimalTreeToken.tree(from: tokens(for: value))
    }

    /// Encodes `value` to the same tree, as a flat list.
    static func tokens(for value: some Encodable) throws -> [MinimalTreeToken] {
        let encoder = BoxedEncoder(codingPath: [])
        try value.encode(to: encoder)
        if case .unwritten = encoder.box.content {
            throw EncodingError.invalidValue(value, EncodingError.Context(
                codingPath: [], debugDescription: "Top-level \(type(of: value)) did not encode any values."
            ))
        }
        return MinimalTreeToken.list(for: encoder.box)
    }
}
