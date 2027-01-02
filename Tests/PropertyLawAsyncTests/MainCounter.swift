/// Something for `MainActor` to do that isn't a constant.
@MainActor enum MainCounter {
    private static var count = 0

    static func add() {
        count += 1
    }
}
