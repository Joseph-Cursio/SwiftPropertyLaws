/// A signed-in user, and the README's example of a race: `refresh` looks at
/// `isSignedIn` before it waits for the name, and not again after.
actor Session {
    private(set) var name: String?
    private var isSignedIn = true

    func refresh(_ loadName: @Sendable () async -> String) async {
        guard isSignedIn else { return }
        name = await loadName()
    }

    func signOut() {
        isSignedIn = false
        name = nil
    }
}
