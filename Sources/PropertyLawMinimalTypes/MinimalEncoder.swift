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
    /// Returns whether it is one now: something of another kind stays as it is.
    @discardableResult
    func becomeDictionary() -> Bool {
        if case .dictionary = content { return true }
        guard case .unwritten = content else { return false }
        content = .dictionary([:])
        return true
    }

    /// Makes this an array, in the same way.
    @discardableResult
    func becomeArray() -> Bool {
        if case .array = content { return true }
        guard case .unwritten = content else { return false }
        content = .array([])
        return true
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

/// The containers that one call of `MinimalEncoder.encode` refused. Every encoder and container of the
/// call shares it. `Encoder` can't throw where a container is asked for, so the call throws at the end,
/// whatever the types in between do.
final class RefusalRecord {
    /// A container was refused while a value was being encoded that hasn't finished.
    private var pending: EncodingError.Context?
    /// The first refusal, with the innermost value it happened in.
    private(set) var error: EncodingError?

    var isPending: Bool { pending != nil }
    var isEmpty: Bool { pending == nil && error == nil }

    func add(_ context: EncodingError.Context) {
        if isEmpty { pending = context }
    }

    /// Ties a refusal that has no value yet to `value`, which has been encoded or has thrown.
    ///
    /// `hadPending` is what `isPending` was before `value` was encoded. If it was true, the refusal
    /// belongs to the type that encoded `value`.
    func settle(_ value: some Encodable, hadPending: Bool = false) {
        guard !hadPending, let context = pending else { return }
        pending = nil
        error = .invalidValue(value, context)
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
    let refusals: RefusalRecord

    init(codingPath: [any CodingKey], refusals: RefusalRecord, box: EncodedBox = EncodedBox()) {
        self.codingPath = codingPath
        self.refusals = refusals
        self.box = box
    }

    func container<Key: CodingKey>(keyedBy _: Key.Type) -> KeyedEncodingContainer<Key> {
        let place = box.becomeDictionary() ? box : refuse("A keyed", after: "an unkeyed", .dictionary([:]))
        return KeyedEncodingContainer(KeyedContainer<Key>(codingPath: codingPath, refusals: refusals, box: place))
    }

    func unkeyedContainer() -> any UnkeyedEncodingContainer {
        let place = box.becomeArray() ? box : refuse("An unkeyed", after: "a keyed", .array([]))
        return UnkeyedContainer(codingPath: codingPath, refusals: refusals, box: place)
    }

    func singleValueContainer() -> any SingleValueEncodingContainer {
        SingleValueContainer(codingPath: codingPath, refusals: refusals, box: box)
    }

    /// Notes that the type asked for a container after it wrote something of another kind, where
    /// `JSONEncoder` stops the test run. What it writes there goes to the box returned, and nowhere else.
    private func refuse(_ kind: String, after other: String, _ content: EncodedBox.Content) -> EncodedBox {
        refusals.add(EncodingError.Context(codingPath: codingPath, debugDescription: """
            \(kind) container can't follow a single value or \(other) container on the same encoder. \
            Encode everything in one container instead.
            """))
        return EncodedBox(content)
    }
}

/// Converts one primitive to its exact case. The whole point of the type lives here: the width
/// and signedness a value was encoded with survive into the tree.
enum PrimitiveEncoding {
    /// What `value` wrote, still as boxes, so that a container can add to it.
    static func content(
        _ value: some Encodable, codingPath: [any CodingKey], refusals: RefusalRecord
    ) throws -> EncodedBox.Content {
        if let leaf = value as? any MinimalLeaf { return .value(leaf.minimalValue) }
        let nested = BoxedEncoder(codingPath: codingPath, refusals: refusals)
        let hadPending = refusals.isPending
        // Called from here and not from a helper: a deep value would run out of stack sooner.
        defer { refusals.settle(value, hadPending: hadPending) }
        try value.encode(to: nested)
        return nested.box.content
    }
}

struct KeyedContainer<Key: CodingKey>: KeyedEncodingContainerProtocol {
    let codingPath: [any CodingKey]
    let refusals: RefusalRecord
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

    /// Stops the test run when `key` holds something else already, unless there is an error to throw.
    private func requireRoom(_ isKept: Bool, for key: any CodingKey) {
        precondition(
            isKept || !refusals.isEmpty, "MinimalEncoder: key '\(key.stringValue)' already holds something else"
        )
    }

    private func superEncoder(under key: any CodingKey) -> BoxedEncoder {
        let nested = EncodedBox()
        store(nested, for: key)
        return BoxedEncoder(codingPath: codingPath + [key], refusals: refusals, box: nested)
    }

    mutating func encodeNil(forKey key: Key) throws { store(EncodedBox(.value(.null)), for: key) }

    mutating func encode(_ value: some Encodable, forKey key: Key) throws {
        let path = codingPath + [key]
        store(EncodedBox(try PrimitiveEncoding.content(value, codingPath: path, refusals: refusals)), for: key)
    }

    mutating func nestedContainer<NestedKey: CodingKey>(
        keyedBy _: NestedKey.Type, forKey key: Key
    ) -> KeyedEncodingContainer<NestedKey> {
        let nested = nestedBox(for: key)
        let isKept = nested.becomeDictionary()
        requireRoom(isKept, for: key)
        let place = isKept ? nested : EncodedBox(.dictionary([:]))
        return KeyedEncodingContainer(
            KeyedContainer<NestedKey>(codingPath: codingPath + [key], refusals: refusals, box: place)
        )
    }

    mutating func nestedUnkeyedContainer(forKey key: Key) -> any UnkeyedEncodingContainer {
        let nested = nestedBox(for: key)
        let isKept = nested.becomeArray()
        requireRoom(isKept, for: key)
        let place = isKept ? nested : EncodedBox(.array([]))
        return UnkeyedContainer(codingPath: codingPath + [key], refusals: refusals, box: place)
    }

    mutating func superEncoder() -> any Encoder { superEncoder(under: SuperclassKey.superclass) }
    mutating func superEncoder(forKey key: Key) -> any Encoder { superEncoder(under: key) }
}

struct UnkeyedContainer: UnkeyedEncodingContainer {
    let codingPath: [any CodingKey]
    let refusals: RefusalRecord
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
        append(try PrimitiveEncoding.content(value, codingPath: codingPath, refusals: refusals))
    }

    mutating func nestedContainer<NestedKey: CodingKey>(
        keyedBy _: NestedKey.Type
    ) -> KeyedEncodingContainer<NestedKey> {
        let item = append(.dictionary([:]))
        return KeyedEncodingContainer(
            KeyedContainer<NestedKey>(codingPath: codingPath, refusals: refusals, box: item)
        )
    }

    mutating func nestedUnkeyedContainer() -> any UnkeyedEncodingContainer {
        Self(codingPath: codingPath, refusals: refusals, box: append(.array([])))
    }

    mutating func superEncoder() -> any Encoder {
        BoxedEncoder(codingPath: codingPath, refusals: refusals, box: append(.unwritten))
    }
}

struct SingleValueContainer: SingleValueEncodingContainer {
    let codingPath: [any CodingKey]
    let refusals: RefusalRecord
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
        let nested = BoxedEncoder(codingPath: codingPath, refusals: refusals)
        let hadPending = refusals.isPending
        defer { refusals.settle(value, hadPending: hadPending) }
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
    /// Throws an `EncodingError` for a value that writes nothing, as `JSONEncoder` does. Throws one too
    /// when a type asks for a container after it wrote something of another kind on the same encoder,
    /// such as a number. `JSONEncoder` stops the process there.
    public static func encode(_ value: some Encodable) throws -> MinimalCodableValue {
        try MinimalTreeToken.tree(from: tokens(for: value))
    }

    /// Encodes `value` to the same tree, as a flat list.
    static func tokens(for value: some Encodable) throws -> [MinimalTreeToken] {
        let refusals = RefusalRecord()
        let encoder = BoxedEncoder(codingPath: [], refusals: refusals)
        do {
            try value.encode(to: encoder)
            refusals.settle(value)
        } catch {
            refusals.settle(value)
            throw refusals.error ?? error
        }
        if let refusal = refusals.error { throw refusal }
        if case .unwritten = encoder.box.content {
            throw EncodingError.invalidValue(value, EncodingError.Context(
                codingPath: [], debugDescription: "Top-level \(type(of: value)) did not encode any values."
            ))
        }
        return MinimalTreeToken.list(for: encoder.box)
    }
}
