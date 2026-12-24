/// The numbers a scenario's values are made from.
enum KitInputs: Sendable {
    /// Each trial makes its values from numbers drawn at random from the range.
    case drawn(ClosedRange<Int>)
    /// One value for each number of the range, and every pair and triple of them is tried.
    case every(ClosedRange<Int>)
}
