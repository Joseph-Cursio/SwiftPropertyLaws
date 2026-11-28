/// Replay-strictness policy for `LawCheckOptions.expectedReplayEnvironment`.
/// Defaults to `.exact`; relaxations are escape hatches for legitimate
/// toolchain bumps where the seed is still expected to be deterministic.
///
/// A relaxation accepts environment drift. It never relaxes
/// `Environment.scheduling` or `Environment.threading`: a different
/// scheduling strategy is not drift, it draws different inputs and schedules
/// from the same seed, and a different threading model runs different jobs
/// from it, so a stored seed cannot replay under either whatever the
/// toolchain or backend.
public enum EnvironmentRelaxation: Sendable, Hashable {
    /// Every fingerprint field must match.
    case exact

    /// The backend identity, scheduling strategy and threading model must match; the Swift
    /// version and generator schema may differ. Useful when bumping the Swift
    /// toolchain across a CI run on a backend whose RNG didn't change.
    case matchBackendOnly

    /// The Swift version, scheduling strategy and threading model must match; the backend
    /// and generator schema may differ. Useful when swapping backends in
    /// development and the test is generator-schema-stable.
    case matchSwiftVersionOnly

    func matches(expected: Environment, actual: Environment) -> Bool {
        guard expected.scheduling == actual.scheduling, expected.threading == actual.threading else {
            return false
        }
        switch self {
        case .exact:
            return expected == actual

        case .matchBackendOnly:
            return expected.backendIdentity == actual.backendIdentity

        case .matchSwiftVersionOnly:
            return expected.swiftVersion == actual.swiftVersion
        }
    }
}

/// Thrown when a caller asks the kit to replay against an environment
/// fingerprint that doesn't match the live one (PRD §4.6).
///
/// The PRD's failure mode this guards against: a CI artifact stored months
/// earlier carries `seed = "..."` recorded under Swift 6.1 + backend X. A
/// replay run on Swift 6.2 + backend Y, with the same seed string but a
/// different RNG-feeding generator schema, would silently re-roll a
/// *different* test under the same seed label. The mismatch is loud rather
/// than silent.
public struct ReplayEnvironmentMismatch: Error, Sendable, CustomStringConvertible {
    public let expected: Environment
    public let actual: Environment

    public init(expected: Environment, actual: Environment) {
        self.expected = expected
        self.actual = actual
    }

    public var description: String {
        var diffs: [String] = []
        if expected.swiftVersion != actual.swiftVersion {
            diffs.append("swiftVersion: \(expected.swiftVersion) → \(actual.swiftVersion)")
        }
        if expected.backendIdentity != actual.backendIdentity {
            diffs.append("backend: \(expected.backendIdentity) → \(actual.backendIdentity)")
        }
        if expected.generatorSchemaHash != actual.generatorSchemaHash {
            diffs.append(
                "generatorSchema: \(expected.generatorSchemaHash) → \(actual.generatorSchemaHash)"
            )
        }
        if expected.scheduling != actual.scheduling {
            // `nil` is how a FIFO fingerprint records its strategy.
            diffs.append("scheduling: \(expected.scheduling ?? "fifo") → \(actual.scheduling ?? "fifo")")
        }
        if expected.threading != actual.threading {
            // `nil` is how a fingerprint records splitting at hops.
            diffs.append(
                "threading: \(expected.threading ?? "split-at-hops") → \(actual.threading ?? "split-at-hops")"
            )
        }
        let body = diffs.isEmpty ? "<no field-level diff>" : diffs.joined(separator: "; ")
        return "ReplayEnvironmentMismatch — \(body)"
    }
}
