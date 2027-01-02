/// Two tasks that write to one actor. The second one's value is the last in the
/// default order, and the first one's in about half of the seeded orders. It
/// needs no hop, so the compiler and the build have little say in it.
actor LastWriter {
    private var value = 0

    private func write(_ newValue: Int) {
        value = newValue
    }

    static func race() async -> Int {
        let writer = LastWriter()
        async let first: Void = writer.write(1)
        async let second: Void = writer.write(2)
        _ = await (first, second)
        return await writer.value
    }
}
