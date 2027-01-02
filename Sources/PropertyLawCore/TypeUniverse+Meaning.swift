/// Whether two spellings in different places mean one type.
extension TypeUniverse {

    /// The type that `spelling` refers to, also by way of typealiases.
    func shape(_ spelling: String, from scope: Scope) -> TypeShape? {
        var spelling = spelling
        var scope = scope
        // A chain of typealiases is short, unless it goes round in a circle.
        for _ in 0 ..< Self.longestChain {
            switch lookup(spelling, from: scope) {
            case .shape(let shape):
                return shape

            case .alias(let alias):
                spelling = alias.underlying
                scope = Scope(home: alias.home)

            case .failed:
                return nil
            }
        }
        return nil
    }

    /// How to write `spelling`, which stands in `origin`, so that it means the
    /// same in `target`. `nil` if that isn't known.
    ///
    /// `Kind` in the wrapper `Level` is `Level.Kind` in a struct that uses it.
    func spelling(of spelling: String, writtenIn origin: Scope, for target: Scope) -> String? {
        guard let meaning = meaning(of: spelling, from: origin) else { return nil }
        var names = [spelling]
        if let shape = shape(spelling, from: origin) {
            names += [shape.name] + [shape.home.module].compactMap(\.self).map { "\($0).\(shape.name)" }
        }
        return names.first { self.meaning(of: $0, from: target) == meaning }
    }

    /// Two typealiases in two modules, or one and the type that it stands for.
    func areOneType(_ declarations: [Declaration]) -> Bool {
        let meanings = declarations.map { declaration -> String? in
            switch declaration {
            case .shape(let shape): return Self.meaning(of: shape)
            case .alias(let alias): return meaning(of: alias.underlying, from: Scope(home: alias.home))
            }
        }
        return !meanings.contains(nil) && Set(meanings).count == 1
    }

    /// A text that is the same for all spellings of one type. `nil` if the
    /// spelling is ambiguous, or stands for a type that no test can name.
    private func meaning(of spelling: String, from scope: Scope, depth: Int = longestChain) -> String? {
        guard depth > 0 else { return nil }
        let text = DerivationStrategist.trimmed(spelling)
        let parts = DerivationStrategist.componentTypeNames(of: text)
        guard parts.isEmpty else {
            var result = text
            for part in parts {
                guard let meaning = meaning(of: part, from: scope, depth: depth - 1) else { return nil }
                result += "|" + meaning
            }
            return result
        }
        switch lookup(text, from: scope) {
        case .shape(let shape): return Self.meaning(of: shape)
        case .alias(let alias): return meaning(of: alias.underlying, from: Scope(home: alias.home), depth: depth - 1)
        case .failed(.notInUniverse): return text
        case .failed: return nil
        }
    }

    private static func meaning(of shape: TypeShape) -> String {
        "\(shape.home.module ?? "")/\(shape.name)"
    }

    private static let longestChain = 6
}
