import PropertyLawAsync
import Testing

/// `withJobOrders` as a user has it: this target imports only what is public.
/// A failure that is meant to happen is caught with `withKnownIssue`.
struct WithJobOrdersTests {
    private struct StillSignedIn: Error {}

    private static func nameAfterSigningOut(_ clock: LawClock) async -> String? {
        let session = Session()
        async let signOut: Void = session.signOut()
        async let refresh: Void = session.refresh {
            try? await clock.sleep(for: .seconds(1))
            return "Ada"
        }
        _ = await (signOut, refresh)
        return await session.name
    }

    /// What the call around `body` throws, in words.
    private static func message(of call: () async throws -> Void) async -> String {
        do {
            try await call()
            return ""
        } catch {
            return "\(error)"
        }
    }

    @Test func theDefaultOrderMissesTheRace() async throws {
        try await withJobOrders(seeds: 0) { clock in
            #expect(await Self.nameAfterSigningOut(clock) == nil)
        }
    }

    @Test func seededOrdersFindIt() async {
        let message = await Self.message {
            try await withJobOrders { clock in
                if await Self.nameAfterSigningOut(clock) != nil { throw StillSignedIn() }
            }
        }
        #expect(message.contains("It passed in the default order"))
        #expect(message.contains("\n  It threw an error: StillSignedIn()\n  Replay with seed: "))
    }

    /// The number in the message is all that is needed to see the failure again.
    @Test func theSeedInTheMessageFailsAgain() async throws {
        let message = await Self.message {
            try await withJobOrders { clock in
                if await Self.nameAfterSigningOut(clock) != nil { throw StillSignedIn() }
            }
        }
        let after = try #require(message.split(separator: "withJobOrders(replaying: ").last)
        let seed = try #require(UInt64(after.prefix(while: \.isNumber)))
        await #expect(throws: (any Error).self) {
            try await withJobOrders(replaying: seed) { clock in
                if await Self.nameAfterSigningOut(clock) != nil { throw StillSignedIn() }
            }
        }
    }

    @Test func theFixedSessionPasses() async throws {
        try await withJobOrders { clock in
            let session = FixedSession()
            async let signOut: Void = session.signOut()
            async let refresh: Void = session.refresh {
                try? await clock.sleep(for: .seconds(1))
                return "Ada"
            }
            _ = await (signOut, refresh)
            #expect(await session.name == nil)
        }
    }

    /// An expectation in a helper in another file is one of this test's. If it
    /// were recorded against no test, `withKnownIssue` would say that none came.
    @Test func aHelperInAnotherFileFailsThisTest() async throws {
        try await withKnownIssue {
            try await withJobOrders { clock in
                expectSignedOut(await Self.nameAfterSigningOut(clock))
            }
        } matching: { issue in
            issue.comments.contains("still signed in") || issue.error != nil
        }
    }

    @Test func confirmationsAreCounted() async throws {
        try await confirmation(expectedCount: 4) { confirm in
            try await withJobOrders(seeds: 3) { _ in confirm() }
        }
    }

    @Test(arguments: [1, 2])
    func aTestWithArgumentsKeepsItsCase(number: Int) async throws {
        try await withJobOrders(seeds: 1) { _ in
            #expect(Test.Case.current != nil)
            #expect(number > 0)
        }
    }
}
