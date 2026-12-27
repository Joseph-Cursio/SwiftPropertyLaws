/// A correct signed integer that holds only -2, -1, 0 and 1.
///
/// `max` is 1 here, so `max * min` fits, which it does in no wider signed type.
/// The literal 2 doesn't fit and stops the process, as it does for any integer
/// type too narrow for its literal.
struct TwoBitInteger: FixedWidthInteger, SignedInteger, Sendable, CustomStringConvertible {
    static let bitWidth = 2
    static let min = Self(integerLiteral: -2)
    static let max = Self(integerLiteral: 1)

    let value: Int8

    var words: Int8.Words { value.words }
    var magnitude: UInt8 { value.magnitude }
    var trailingZeroBitCount: Int { Swift.min(value.trailingZeroBitCount, 2) }
    var leadingZeroBitCount: Int { (value & 0b11).leadingZeroBitCount - 6 }
    var nonzeroBitCount: Int { (value & 0b11).nonzeroBitCount }
    var byteSwapped: Self { self }
    var description: String { "\(value)" }

    init(integerLiteral value: Int8) {
        precondition((-2 ... 1).contains(value), "\(value) doesn't fit in two bits")
        self.value = value
    }
    init<T: BinaryInteger>(truncatingIfNeeded source: T) {
        value = (Int8(truncatingIfNeeded: source) << 6) >> 6
    }
    init<T: BinaryInteger>(_ source: T) { self.init(integerLiteral: Int8(source)) }
    init?<T: BinaryInteger>(exactly source: T) {
        guard let candidate = Int8(exactly: source), (-2 ... 1).contains(candidate) else { return nil }
        value = candidate
    }
    init<T: BinaryFloatingPoint>(_ source: T) { self.init(integerLiteral: Int8(source)) }
    init?<T: BinaryFloatingPoint>(exactly source: T) {
        guard let candidate = Int8(exactly: source) else { return nil }
        self.init(exactly: candidate)
    }
    init(_truncatingBits source: UInt) { self.init(truncatingIfNeeded: source) }

    /// The exact result, which always fits in an `Int8`, cut to two bits.
    private static func reporting(_ exact: Int8) -> (partialValue: Self, overflow: Bool) {
        let partial = Self(truncatingIfNeeded: exact)
        return (partial, partial.value != exact)
    }

    func addingReportingOverflow(_ rhs: Self) -> (partialValue: Self, overflow: Bool) {
        Self.reporting(value + rhs.value)
    }
    func subtractingReportingOverflow(_ rhs: Self) -> (partialValue: Self, overflow: Bool) {
        Self.reporting(value - rhs.value)
    }
    func multipliedReportingOverflow(by rhs: Self) -> (partialValue: Self, overflow: Bool) {
        Self.reporting(value * rhs.value)
    }
    func dividedReportingOverflow(by rhs: Self) -> (partialValue: Self, overflow: Bool) {
        rhs.value == 0 ? (self, true) : Self.reporting(value / rhs.value)
    }
    func remainderReportingOverflow(dividingBy rhs: Self) -> (partialValue: Self, overflow: Bool) {
        rhs.value == 0 ? (self, true) : Self.reporting(value % rhs.value)
    }
    func dividingFullWidth(_ dividend: (high: Self, low: UInt8)) -> (quotient: Self, remainder: Self) {
        let whole = dividend.high.value * 4 + Int8(dividend.low)
        return (Self(whole / value), Self(whole % value))
    }

    // Needed: without it the standard library's default `<` never returns.
    static func < (lhs: Self, rhs: Self) -> Bool { lhs.value < rhs.value }

    static func + (lhs: Self, rhs: Self) -> Self { Self(lhs.value + rhs.value) }
    static func - (lhs: Self, rhs: Self) -> Self { Self(lhs.value - rhs.value) }
    static func * (lhs: Self, rhs: Self) -> Self { Self(lhs.value * rhs.value) }
    static func / (lhs: Self, rhs: Self) -> Self { Self(lhs.value / rhs.value) }
    static func % (lhs: Self, rhs: Self) -> Self { Self(lhs.value % rhs.value) }
    static func *= (lhs: inout Self, rhs: Self) { lhs = lhs * rhs }
    static func /= (lhs: inout Self, rhs: Self) { lhs = lhs / rhs }
    static func %= (lhs: inout Self, rhs: Self) { lhs = lhs % rhs }
    static func &= (lhs: inout Self, rhs: Self) { lhs = Self(lhs.value & rhs.value) }
    static func |= (lhs: inout Self, rhs: Self) { lhs = Self(lhs.value | rhs.value) }
    static func ^= (lhs: inout Self, rhs: Self) { lhs = Self(lhs.value ^ rhs.value) }
}
