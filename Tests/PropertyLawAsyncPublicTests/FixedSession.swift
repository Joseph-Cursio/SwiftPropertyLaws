/// The same without the race.
actor FixedSession {
    private(set) var name: String?
    private var isSignedIn = true

    func refresh(_ loadName: @Sendable () async -> String) async {
        guard isSignedIn else { return }
        let loaded = await loadName()
        guard isSignedIn else { return }
        name = loaded
    }

    func signOut() {
        isSignedIn = false
        name = nil
    }
}
