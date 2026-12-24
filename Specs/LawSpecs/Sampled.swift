import PropertyBased
import PropertyLawKit

/// A type whose values are written in the type itself, where the feature shows them.
protocol Sampled: Sendable {
    static var samples: [Self] { get }
}

extension Sampled {
    /// Draws one of the type's own values each time.
    static var drawn: Generator<Self, Shrink.Integer<Int>> {
        Every.elements("value", in: samples).generator
    }

    /// Every one of the type's own values, in order.
    static var walked: Enumeration<Self> {
        Every.elements("value", in: samples)
    }
}
