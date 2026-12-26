/// One node of a ``MinimalCodableValue``, without the nodes inside it.
///
/// A tree is built from a flat list of these, and sent as one, each container before what it holds.
/// The tree's own `Codable` nests as the tree does, with several levels of calls for each of its
/// own, and runs out of stack on a tree that is not very deep. Neither direction here calls itself.
enum MinimalTreeToken: Codable {
    /// Any case but `.array` and `.dictionary`.
    case leaf(MinimalCodableValue)
    /// An array. The next `count` trees in the list are its items.
    case array(count: Int)
    /// A dictionary. The next trees in the list are its values, one for each key, in this order.
    case dictionary(keys: [String])

    /// The tokens for what was written to `box` and to the boxes inside it.
    static func list(for box: EncodedBox) -> [Self] {
        var tokens: [Self] = []
        // What is still to be listed, the next one last.
        var pending = [box]
        while let next = pending.popLast() {
            switch next.content {
            case .unwritten:
                tokens.append(.dictionary(keys: []))

            case let .value(value):
                tokens.append(.leaf(value))

            case let .array(items):
                tokens.append(.array(count: items.count))
                pending.append(contentsOf: items.reversed())

            case let .dictionary(entries):
                let ordered = Array(entries)
                tokens.append(.dictionary(keys: ordered.map(\.key)))
                pending.append(contentsOf: ordered.reversed().map(\.value))
            }
        }
        return tokens
    }

    /// The tree that `tokens` were made from.
    ///
    /// It reads the list from its end, so a container's contents are whole before it is reached.
    static func tree(from tokens: [Self]) throws -> MinimalCodableValue {
        // The trees no container has taken yet, the one that comes first in the list last.
        var finished: [MinimalCodableValue] = []

        func take(_ count: Int) throws -> [MinimalCodableValue] {
            guard (0 ... finished.count).contains(count) else {
                throw MinimalDecodingError(
                    description: "damaged bytes: a container of \(count) has \(finished.count) values after it"
                )
            }
            defer { finished.removeLast(count) }
            return finished.suffix(count).reversed()
        }

        for token in tokens.reversed() {
            switch token {
            case let .leaf(value):
                finished.append(value)

            case let .array(count):
                finished.append(.array(try take(count)))

            case let .dictionary(keys):
                let entries = zip(keys, try take(keys.count))
                finished.append(.dictionary(Dictionary(entries) { _, last in last }))
            }
        }
        guard let tree = finished.first, finished.count == 1 else {
            throw MinimalDecodingError(description: "damaged bytes: expected one value, found \(finished.count)")
        }
        return tree
    }
}
