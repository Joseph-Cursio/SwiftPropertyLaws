import PropertyBased

/// Violates CaseIterable.exactlyOnce. `business` was added later, and the
/// `allCases` written by hand doesn't list it.
enum ForgottenCase: CaseIterable, Hashable, Sendable {
    case free, team, business

    static let allCases: [Self] = [.free, .team]
}

/// Has a case and lists none.
enum NoCasesListed: CaseIterable, Hashable, Sendable {
    case only

    static let allCases: [Self] = []
}

/// Lists one case twice and leaves out another, so that the count is right.
enum SwappedCase: CaseIterable, Hashable, Sendable {
    case free, team, business

    static let allCases: [Self] = [.free, .team, .team]
}

/// Violates CaseIterable.exactlyOnce. The allCases getter is hand-rolled
/// (compiler can't synthesize on a struct), and it lists `.alpha` twice —
/// the canonical "duplicate case in allCases" failure mode.
struct DuplicatingCases: CaseIterable, Hashable, Sendable, CustomStringConvertible {
    let label: String

    static var allCases: [Self] {
        [
            Self(label: "alpha"),
            Self(label: "beta"),
            Self(label: "alpha"),
        ]
    }

    var description: String { "DC(\(label))" }
}

extension Gen where Value == DuplicatingCases {
    static func duplicatingCases() -> Generator<DuplicatingCases, some SendableSequenceType> {
        Gen<DuplicatingCases?>.element(of: DuplicatingCases.allCases).compactMap(\.self)
    }
}
