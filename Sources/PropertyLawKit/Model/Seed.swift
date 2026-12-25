import PropertyBased

/// Opaque, replayable seed for a property law check.
///
/// Carries the four `UInt64`s that `Xoshiro` uses as its state, but exposes
/// them as named scalar fields rather than a 4-tuple. The `description` is
/// the base64 form returned by `Xoshiro.currentSeed` on Foundation platforms,
/// which makes seeds copy-pasteable from CI logs into ``Seed/init(base64:)``
/// for replay.
///
/// `Xoshiro` can't start from four zeros: it would produce nothing but zeros.
/// The kit's own backend and drivers replace such a seed with a fixed one, and
/// the result gives the seed that was used. Another backend is handed the zeros.
public struct Seed: Sendable, Hashable, CustomStringConvertible {
    public let stateA: UInt64
    public let stateB: UInt64
    public let stateC: UInt64
    public let stateD: UInt64

    public init(stateA: UInt64, stateB: UInt64, stateC: UInt64, stateD: UInt64) {
        self.stateA = stateA
        self.stateB = stateB
        self.stateC = stateC
        self.stateD = stateD
    }

    public init?(base64: String) {
        guard let rng = Xoshiro(seed: base64) else { return nil }
        let state = rng.currentState
        self.init(stateA: state.0, stateB: state.1, stateC: state.2, stateD: state.3)
    }

    public var description: String {
        Xoshiro(seed: (stateA, stateB, stateC, stateD)).currentSeed
    }

    /// Build the `Xoshiro` value the upstream API expects. Bridges between
    /// our scalar storage and the upstream's 4-tuple seed parameter; the
    /// tuple appears only as a literal expression in this file.
    ///
    /// From an all-zero state every draw is 0, and the standard library retries
    /// a draw of 0 for ever when a range's size isn't a power of two. So that
    /// one state is replaced. Any other is used as it is, because stored seeds
    /// must go on replaying the same draws.
    func makeXoshiro() -> Xoshiro {
        let start = self == Self.zeros ? Self.replacementForZeros : self
        return Xoshiro(seed: (start.stateA, start.stateB, start.stateC, start.stateD))
    }

    /// The first four outputs of SplitMix64 from 0, which is how `Xoshiro`'s
    /// authors recommend making a state from a small seed.
    private static let replacementForZeros = Self(
        stateA: 0xE220_A839_7B1D_CDAF, stateB: 0x6E78_9E6A_A1B9_65F4,
        stateC: 0x06C4_5D18_8009_454F, stateD: 0xF88B_B8A8_724C_81EC
    )

    private static let zeros = Self(stateA: 0, stateB: 0, stateC: 0, stateD: 0)

    /// Build a `Seed` from a `Xoshiro`'s current state. Inverse of
    /// `makeXoshiro()`, except for the seed of zeros.
    init(xoshiro: Xoshiro) {
        let state = xoshiro.currentState
        self.init(stateA: state.0, stateB: state.1, stateC: state.2, stateD: state.3)
    }
}
