Feature: An operator that gets stuck, or leaves the simulated clock, is reported
  The lifetime laws run an operator on a simulated clock. Its time moves only when every task is waiting, so a wait on
  it takes no real time, and an operator that can never go on is reported instead of blocking the test. Work that leaves
  the clock can't be judged, and is reported as escaped.

  Rule: An operator that can't go on is reported as a hang, with the reason

    Scenario: Nothing will ever wake the consumer
      Given the operator:
        """swift
        func relayedWithoutEnd(_ source: LifetimeProbeSource<Int>) -> AsyncThrowingStream<Int, any Error> {
            AsyncThrowingStream { continuation in
                let reader = Task {
                    for try await element in source {
                        continuation.yield(element)
                    }
                }
                continuation.onTermination = { _ in reader.cancel() }
            }
        }
        """
      And a source that yields "1"
      When the operator is checked
      Then the check throws, naming these laws:
        | law                                               | tier   |
        | AsyncLifetime.failureReachesConsumerWithoutDemand | Strict |
        | AsyncLifetime.finishedStaysFinished               | Strict |
      And the counterexample to "AsyncLifetime.finishedStaysFinished" mentions "source = []; hang: virtual-time deadlock at 0.0 seconds"

    # Cancelling a task doesn't cancel another task whose value it is waiting for.
    Scenario: A cancelled consumer is kept waiting
      Given the operator:
        """swift
        struct ReadsInATask: AsyncSequence, Sendable {
            let source: LifetimeProbeSource<Int>

            func makeAsyncIterator() -> Iterator {
                Iterator(reading: source.makeAsyncIterator())
            }

            struct Iterator: AsyncIteratorProtocol {
                var reading: LifetimeProbeSource<Int>.AsyncIterator

                mutating func next() async throws -> Int? {
                    let start = reading
                    let (result, rest) = await Task {
                        var rest = start
                        do {
                            return (Result<Int?, any Error>.success(try await rest.next()), rest)
                        } catch {
                            return (.failure(error), rest)
                        }
                    }.value
                    reading = rest
                    return try result.get()
                }
            }
        }
        """
      And a source that yields "1"
      When the operator is checked
      Then the check throws, naming these laws:
        | law                                       | tier   |
        | AsyncLifetime.cancellationReachesUpstream | Strict |
      And the counterexample to "AsyncLifetime.cancellationReachesUpstream" mentions "hang: the consumer was cancelled and its next() never returned, so the operator ignores cancellation"

  Rule: Work that leaves the clock is reported as escaped

    Scenario: The operator goes through the main actor
      Given the operator:
        """swift
        func passedThroughTheMainActor(_ source: LifetimeProbeSource<Int>) -> some AsyncSequence & Sendable {
            source.map { element in
                await MainActor.run { element }
            }
        }
        """
      And a source that yields "1"
      When the operator is checked
      Then the check throws, naming these laws:
        | law                                                   | tier   |
        | AsyncLifetime.releasesUpstreamWhenConsumerLeaves      | Strict |
        | AsyncLifetime.cancellationReachesUpstream             | Strict |
        | AsyncLifetime.failureReachesConsumerWithoutDemand     | Strict |
        | AsyncLifetime.finishedStaysFinished                   | Strict |
        | AsyncLifetime.releasesUpstreamWhenSequenceDroppedLast | Strict |
      And the counterexample to "AsyncLifetime.finishedStaysFinished" mentions "source = [1]; escaped: work escaped the virtual-time scheduler"

    Scenario: An ordinary actor stays on the clock
      Given the operator:
        """swift
        func passedThroughAnActor(_ source: LifetimeProbeSource<Int>) -> some AsyncSequence & Sendable {
            let total = RunningTotal()
            return source.map { element in
                await total.add(element)
            }
        }

        actor RunningTotal {
            private var sum = 0

            func add(_ amount: Int) -> Int {
                sum += amount
                return sum
            }
        }
        """
      And sources of 1 to 6 random numbers
      When the operator is checked
      Then the check throws nothing

    # The real pause ends long after the 100 ms of real time the laws wait for work to come back. Until then it looks the
    # same as a deadlock, so the report says that it may be either.
    Scenario: A long real pause is reported as a hang that may be an escape
      Given the operator:
        """swift
        func withARealPause(_ source: LifetimeProbeSource<Int>) -> some AsyncSequence & Sendable {
            source.map { element in
                try await Task.sleep(for: .seconds(60))
                return element
            }
        }
        """
      And a source that yields "1"
      When the operator is checked
      Then the check throws, naming these laws:
        | law                                               | tier   |
        | AsyncLifetime.failureReachesConsumerWithoutDemand | Strict |
        | AsyncLifetime.finishedStaysFinished               | Strict |
      And the counterexample to "AsyncLifetime.finishedStaysFinished" mentions "hang: virtual-time deadlock at 0.001 seconds, or work that escaped the scheduler"

    # The operator's own work is done when the laws look, but the pause it started isn't.
    Scenario: Work the operator starts and leaves behind is reported too
      Given the operator:
        """swift
        func withWorkLeftBehind(_ source: LifetimeProbeSource<Int>) -> some AsyncSequence & Sendable {
            source.map { element in
                Task {
                    try? await Task.sleep(for: .milliseconds(10))
                }
                return element
            }
        }
        """
      And a source that yields "1"
      When the operator is checked
      Then the counterexample to "AsyncLifetime.finishedStaysFinished" mentions "escaped: work escaped the virtual-time scheduler"

    # Nobody waits for the pause, so there is no deadlock to report either. After 100 ms the task looks the same as one
    # that waits for good, which is no escape.
    Scenario: A long real pause that is left behind isn't noticed
      Given the operator:
        """swift
        func withALongPauseLeftBehind(_ source: LifetimeProbeSource<Int>) -> some AsyncSequence & Sendable {
            source.map { element in
                Task {
                    try? await Task.sleep(for: .seconds(60))
                }
                return element
            }
        }
        """
      And a source that yields "1"
      When the operator is checked
      Then the check throws nothing
