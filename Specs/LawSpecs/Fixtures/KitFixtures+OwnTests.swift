import PropertyLawAsync
import Testing

// The test bodies of own_tests.feature. Each takes the clock that `withJobOrders` gives, so that a scenario can run it
// in the orders it names.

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

func signsOutWhileTheNameLoads(_ clock: LawClock) async throws {
    let session = Session()
    async let signOut: Void = session.signOut()
    async let refresh: Void = session.refresh {
        try? await clock.sleep(for: .seconds(1))
        return "Ada"
    }
    _ = await (signOut, refresh)
    #expect(await session.name == nil)
}

actor Diary {
    private(set) var entries = ""

    func note(_ entry: String) {
        entries += entry
    }
}

func writesRightAfterATask(_: LawClock) async throws {
    let diary = Diary()
    let task = Task { await diary.note("task ") }
    await diary.note("body ")
    await task.value
    #expect(await diary.entries == "body task ")
}

actor Gate {
    private var isOpen = false
    private var waiter: CheckedContinuation<Void, Never>?

    func opened() -> Bool { isOpen }

    func park() async {
        await withCheckedContinuation { waiter = $0 }
    }

    func open() {
        isOpen = true
        waiter?.resume()
        waiter = nil
    }
}

func waitsAtAGate(_ clock: LawClock) async throws {
    let gate = Gate()
    let waiting = Task {
        if await gate.opened() == false {
            try await clock.sleep(for: .seconds(1))
            await gate.park()
        }
    }
    try await clock.sleep(for: .milliseconds(500))
    await gate.open()
    try await waiting.value
}

actor Mailbox {
    private var reader: CheckedContinuation<Void, Never>?

    func read() async {
        await withCheckedContinuation { reader = $0 }
    }
}

func leavesAReader(_ clock: LawClock) async throws {
    let mailbox = Mailbox()
    Task { await mailbox.read() }
    try await clock.sleep(for: .seconds(1))
}

func pausesForAnHour(_ clock: LawClock) async throws {
    let start = clock.now
    try await clock.sleep(for: .seconds(3_600))
    #expect(start.duration(to: clock.now) == .seconds(3_600))
}

func pausesForReal(_: LawClock) async throws {
    try await Task.sleep(for: .milliseconds(10))
}

actor CarefulSession {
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

func signsOutCarefully(_ clock: LawClock) async throws {
    let session = CarefulSession()
    async let signOut: Void = session.signOut()
    async let refresh: Void = session.refresh {
        try? await clock.sleep(for: .seconds(1))
        return "Ada"
    }
    _ = await (signOut, refresh)
    #expect(await session.name == nil)
}

extension KitFixtures {
    static let ownTests = [
        OwnTestFixture("signsOutWhileTheNameLoads", body: signsOutWhileTheNameLoads),
        OwnTestFixture("writesRightAfterATask", body: writesRightAfterATask),
        OwnTestFixture("signsOutCarefully", body: signsOutCarefully),
        OwnTestFixture("waitsAtAGate", body: waitsAtAGate),
        OwnTestFixture("leavesAReader", body: leavesAReader),
        OwnTestFixture("pausesForAnHour", body: pausesForAnHour),
        OwnTestFixture("pausesForReal", comesBack: true, body: pausesForReal),
    ]
}
