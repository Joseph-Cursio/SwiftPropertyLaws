import PropertyLawMacro
import Testing

// Compiling this file is the proof. Outside a type, Swift refuses a macro that
// may add arbitrary names. `@Discoverable` was declared as one, though it adds
// no names at all (issue #202).

@Discoverable(group: "wire")
private func toWire(_ number: Int) -> String { String(number) }

@Discoverable(group: "wire")
private func fromWire(_ text: String) -> Int? { Int(text) }

@Discoverable
private func doubled(_ number: Int) -> Int { number * 2 }

/// `@Discoverable` leaves the functions it marks as they are, in a type and outside one.
struct EndToEndDiscoverableTests {

    @Test func aMarkedFunctionOutsideATypeWorks() {
        #expect(fromWire(toWire(7)) == 7)
        #expect(doubled(7) == 14)
    }

    @Test func aMarkedFunctionInATypeWorks() {
        #expect(EndToEndDiscoverable.read(EndToEndDiscoverable.write(2.5)) == 2.5)
    }
}

private enum EndToEndDiscoverable {
    @Discoverable(group: "text")
    static func write(_ amount: Double) -> String { String(amount) }

    @Discoverable(group: "text")
    static func read(_ text: String) -> Double? { Double(text) }
}
