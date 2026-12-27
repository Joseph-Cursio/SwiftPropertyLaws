/// Sequence-specific configuration (PRD §4.3 Sequence).
///
/// `Sequence` does not require multi-pass iteration in general — sequences
/// that document themselves as single-pass (e.g. `AnyIterator` wrappers,
/// network streams) pass `.singlePass` to suppress the multi-pass and
/// `makeIterator()`-independence checks.
public struct SequenceLawOptions: Sendable, Hashable {
    public enum Passing: Sendable, Hashable {
        case multiPass
        case singlePass
    }

    public var passing: Passing

    /// The number of elements that the `IteratorProtocol` laws read before they
    /// take a sequence for endless. Raise it for a longer sequence whose
    /// `underestimatedCount` is low, such as a long lazy filter. A sequence that
    /// reports a higher `underestimatedCount` is read further: up to 100 times
    /// that count.
    ///
    /// Lower it for an endless sequence that is slow or overflows early. The
    /// `Sequence` laws still read 10,000 elements. See
    /// `checkIteratorProtocolPropertyLaws` for when termination stability reads
    /// less than this limit.
    public var elementLimit: Int

    public init(passing: Passing = .multiPass, elementLimit: Int = 1_000_000) {
        self.passing = passing
        self.elementLimit = elementLimit
    }
}
