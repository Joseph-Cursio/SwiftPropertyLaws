import PropertyLawKit

/// The code the features about a law's inputs show. A feature quotes the text of a closure.
enum InputCode {
    typealias Check = ShownCode<@Sendable () async throws -> [CheckResult]>

    /// The seed of a check that draws at random, so that it draws the same values on every run.
    static let seed = KitWorld.seed

    static let spaces: [ShownCode<@Sendable () -> ShownSpace>] = [
        ShownCode {
            Every.ranges("dates", upTo: 2)
        },
        ShownCode {
            Every.elements("size", in: ["M", "S", "L"])
        },
        ShownCode {
            Every.elements("fruit", in: ["cherry", "plum", "fig", "pear"]) { $0.count }
        },
        ShownCode {
            Every.product(Every.ranges("dates", upTo: 1), Every.subsets("extras", of: 1))
        },
    ]

    static let checks = walks + samples + carriers + comparators
}
