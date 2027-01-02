Feature: Running your own async test in many orders
  An async test runs its tasks in one order, mostly the same one each time, so it can pass with a race in the code.
  `withJobOrders` runs the body of a test in the default order and then once for each seed, where one seed is one order.
  It stops at the first order that fails, and says how to run that one alone. The body pauses on a simulated clock, whose
  time moves only when every task is waiting.

  # Which seed finds a race depends on the compiler and the build, so no scenario names one.

  Rule: Seeded orders find a race that the default order misses

    Scenario: The default order passes a test with a race in the code
      Given the test body:
        """swift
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
        """
      When the test runs in the default order
      Then the test passes

    Scenario: A seeded order finds the race, and running its seed alone finds it again
      Given the test body:
        """swift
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
        """
      When the test runs in the default order and 200 seeded ones
      Then the test fails with a message that mentions "It passed in the default order"
      And the test fails with a message that mentions "Expectation failed: await session.name == nil"
      And the test fails with a message that mentions "Replay with seed: "
      When the seed in the message runs alone
      Then the test fails with a message that mentions "Expectation failed: await session.name == nil"

    # On real threads the task is sometimes first, so a race between the two goes unseen. The README says to start both
    # as tasks.
    Scenario: No order lets a task go before the call that the body makes right after starting it
      Given the test body:
        """swift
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
        """
      When the test runs in the default order and 200 seeded ones
      Then the test passes

    Scenario: With the mistake mended, every order passes
      Given the test body:
        """swift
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
        """
      When the test runs in the default order and 200 seeded ones
      Then the test passes

  Rule: A task that nothing will ever wake is reported

    # The gate opens while the waiter pauses, when nobody is there to be woken. Then the waiter parks for good.
    Scenario: The body waits for it
      Given the test body:
        """swift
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
        """
      When the test runs in the default order
      Then the test fails with a message that mentions "It got stuck, at 1.0 seconds on the clock"

    Scenario: The body returns without it
      Given the test body:
        """swift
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
        """
      When the test runs in the default order
      Then the test fails with a message that mentions "a task that it had started was still waiting"

    Scenario: The task is meant to stay
      Given the test body:
        """swift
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
        """
      And the option allowsUnfinishedTasks is on
      When the test runs in the default order
      Then the test passes

  Rule: Only the simulated clock can be waited for

    Scenario: An hour on it takes no real time
      Given the test body:
        """swift
        func pausesForAnHour(_ clock: LawClock) async throws {
            let start = clock.now
            try await clock.sleep(for: .seconds(3_600))
            #expect(start.duration(to: clock.now) == .seconds(3_600))
        }
        """
      When the test runs in the default order and 200 seeded ones
      Then the test passes
      And it took less than 60 seconds

    Scenario: A test with a real pause can't be judged
      Given the test body:
        """swift
        func pausesForReal(_: LawClock) async throws {
            try await Task.sleep(for: .milliseconds(10))
        }
        """
      When the test runs in the default order
      Then the test fails with a message that mentions "withJobOrders can't judge this test: some of its work left the simulation"
      And the test fails with a message that mentions "This says nothing about your code."
