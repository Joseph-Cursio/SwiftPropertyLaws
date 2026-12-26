import PropertyLawKit
import Testing

/// Derived generators use `boundedForArithmetic()` for every fixed-width integer (issue #140), so
/// its bound has to be small enough for each law, and large enough to be worth drawing from.
///
/// The laws combine at most three values: `x + (y + z)`, `x * (y + z)`, `(x * y) * z`.
@Suite("The bounded integers are small enough for every law")
struct BoundedForArithmeticTests {

    private func expectRoom<Value: FixedWidthInteger & Sendable>(
        in generator: Generator<Value, some SendableSequenceType>,
        for type: Value.Type = Value.self
    ) {
        var random: any SeededRandomNumberGenerator = Xoshiro(seed: (1, 2, 3, 4))
        let drawn = (0 ..< 2_000).map { _ in generator.run(using: &random) }
        let largest = drawn.map(\.magnitude).max() ?? 0
        let bound: Value.Magnitude = 1 << Value.Magnitude(Value.bitWidth / 4)
        #expect(largest <= bound, "\(type)")
        // 2,000 draws reach the bound of a narrow type, and come close to that of a wide one.
        #expect(Value.bitWidth > 16 ? largest > bound - bound / 16 : largest == bound, "\(type)")
        #expect(Value.isSigned == drawn.contains { $0 < 0 }, "\(type)")

        // `Value`'s own arithmetic would trap; this reports it.
        let limit = Value(clamping: bound)
        let square = limit.multipliedReportingOverflow(by: limit)
        let cube = square.partialValue.multipliedReportingOverflow(by: limit)
        #expect(!square.overflow && !cube.overflow, "three \(type)s multiplied")
        #expect(!square.partialValue.multipliedReportingOverflow(by: 2).overflow, "\(type): x * (y + z)")
        // A derived array holds at most 8 elements, and a type may add up all of them.
        #expect(!limit.multipliedReportingOverflow(by: 3 * 8).overflow, "three arrays of \(type) added up")
    }

    @Test func everyFixedWidthInteger() {
        expectRoom(in: Gen<Int>.boundedForArithmetic())
        expectRoom(in: Gen<Int8>.boundedForArithmetic())
        expectRoom(in: Gen<Int16>.boundedForArithmetic())
        expectRoom(in: Gen<Int32>.boundedForArithmetic())
        expectRoom(in: Gen<Int64>.boundedForArithmetic())
        expectRoom(in: Gen<UInt>.boundedForArithmetic())
        expectRoom(in: Gen<UInt8>.boundedForArithmetic())
        expectRoom(in: Gen<UInt16>.boundedForArithmetic())
        expectRoom(in: Gen<UInt32>.boundedForArithmetic())
        expectRoom(in: Gen<UInt64>.boundedForArithmetic())
    }
}
