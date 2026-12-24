Feature: What an AsyncSequence operator owes its source and its consumer
  An operator turns one AsyncSequence into another, and often reads its source in a task of its own.
  `checkAsyncLifetimePropertyLaws` checks what it does once its consumer has stopped listening, or its source has ended:
  whether it lets the source go, passes a failure on, and stays finished.

  # A test calls it like this, and these scenarios do the same with the operator each one shows:
  #
  #   try await checkAsyncLifetimePropertyLaws(for: [Int].self, using: sources) { source, clock in
  #       firstOnly(source)
  #   }
  #
  # `source` yields one trial's elements, some milliseconds apart on a simulated clock, which is there for an operator
  # that waits. Most scenarios give every trial the same source, to show the whole counterexample. For the law
  # finishedStaysFinished, a source of an even number of elements finishes, and one of an odd number fails.

  Rule: An operator that cleans up after itself passes

    # This source finishes. When a source fails, a plain AsyncThrowingStream can break finishedStaysFinished: see below.
    Scenario: One that stops its reader when the consumer leaves
      Given the operator:
        """swift
        func relayed(_ source: LifetimeProbeSource<Int>) -> AsyncThrowingStream<Int, any Error> {
            AsyncThrowingStream { continuation in
                let reader = Task {
                    do {
                        for try await element in source {
                            continuation.yield(element)
                        }
                        continuation.finish()
                    } catch {
                        continuation.finish(throwing: error)
                    }
                }
                continuation.onTermination = { _ in reader.cancel() }
            }
        }
        """
      And a source that yields "1, 2"
      When the operator is checked
      Then these are all the laws checked, and they hold:
        | law                                                   |
        | AsyncLifetime.releasesUpstreamWhenConsumerLeaves      |
        | AsyncLifetime.cancellationReachesUpstream             |
        | AsyncLifetime.failureReachesConsumerWithoutDemand     |
        | AsyncLifetime.finishedStaysFinished                   |
        | AsyncLifetime.releasesUpstreamWhenSequenceDroppedLast |

    Scenario: One that stops reading early owes nothing for a failure it never reached
      Given the operator:
        """swift
        func firstOnly(_ source: LifetimeProbeSource<Int>) -> some AsyncSequence & Sendable {
            source.prefix(1)
        }
        """
      And sources of 1 to 6 random numbers
      When the operator is checked
      Then the check throws nothing

  Rule: Each law that fails says what the operator left undone

    Scenario: Nothing stops the reader when the consumer leaves
      Given the operator:
        """swift
        func relayedWithoutCleanup(_ source: LifetimeProbeSource<Int>) -> AsyncThrowingStream<Int, any Error> {
            AsyncThrowingStream { continuation in
                Task {
                    do {
                        for try await element in source {
                            continuation.yield(element)
                        }
                        continuation.finish()
                    } catch {
                        continuation.finish(throwing: error)
                    }
                }
            }
        }
        """
      And a source that yields "1, 2"
      When the operator is checked
      Then the check throws, naming these laws:
        | law                                                   | tier   |
        | AsyncLifetime.releasesUpstreamWhenConsumerLeaves      | Strict |
        | AsyncLifetime.cancellationReachesUpstream             | Strict |
        | AsyncLifetime.releasesUpstreamWhenSequenceDroppedLast | Strict |
      And the counterexample to "AsyncLifetime.releasesUpstreamWhenConsumerLeaves" is "source = [2]; the consumer called next() once and dropped its iterator, but 1 of the 1 upstream iterators the operator made were never released"

    Scenario: The source's failure is turned into a normal end
      Given the operator:
        """swift
        func relayedHidingFailures(_ source: LifetimeProbeSource<Int>) -> AsyncThrowingStream<Int, any Error> {
            AsyncThrowingStream { continuation in
                let reader = Task {
                    do {
                        for try await element in source {
                            continuation.yield(element)
                        }
                        continuation.finish()
                    } catch {
                        continuation.finish()
                    }
                }
                continuation.onTermination = { _ in reader.cancel() }
            }
        }
        """
      And a source that yields "1, 2"
      When the operator is checked
      Then the check throws, naming these laws:
        | law                                               | tier   |
        | AsyncLifetime.failureReachesConsumerWithoutDemand | Strict |
      And the counterexample to "AsyncLifetime.failureReachesConsumerWithoutDemand" is "source = []; the operator read the upstream failure and then finished without delivering it"

    Scenario: The operator starts over once it has finished
      Given the operator:
        """swift
        struct StartsOver: AsyncSequence, Sendable {
            let source: LifetimeProbeSource<Int>

            func makeAsyncIterator() -> Iterator {
                Iterator(source: source, reading: source.makeAsyncIterator())
            }

            struct Iterator: AsyncIteratorProtocol {
                let source: LifetimeProbeSource<Int>
                var reading: LifetimeProbeSource<Int>.AsyncIterator

                mutating func next() async throws -> Int? {
                    if let element = try await reading.next() {
                        return element
                    }
                    reading = source.makeAsyncIterator()
                    return nil
                }
            }
        }
        """
      And a source that yields "1, 2"
      When the operator is checked
      Then the check throws, naming these laws:
        | law                                 | tier   |
        | AsyncLifetime.finishedStaysFinished | Strict |
      And the counterexample to "AsyncLifetime.finishedStaysFinished" is "source = [2]; the operator emitted 2 on call 2 after it had finished"

    # When the consumer is already waiting, AsyncThrowingStream throws its failure to it twice, in any program. So an
    # operator that returns one, the simplest way to write it, can fail this law though its author did nothing wrong.
    # Should the report name the stream as the cause, or should the law allow it?
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/204
    @undecided
    Scenario: The source fails while the consumer waits on an AsyncThrowingStream
      Given the operator:
        """swift
        func largeOnly(_ source: LifetimeProbeSource<Int>) -> AsyncThrowingStream<Int, any Error> {
            AsyncThrowingStream { continuation in
                let reader = Task {
                    do {
                        for try await element in source where element >= 100 {
                            continuation.yield(element)
                        }
                        continuation.finish()
                    } catch {
                        continuation.finish(throwing: error)
                    }
                }
                continuation.onTermination = { _ in reader.cancel() }
            }
        }
        """
      And a source that yields "1"
      When the operator is checked
      Then the check throws, naming these laws:
        | law                                 | tier   |
        | AsyncLifetime.finishedStaysFinished | Strict |
      And the counterexample to "AsyncLifetime.finishedStaysFinished" is "source = [1]; the operator threw the lifetime probe's upstream failure on call 1 after it had finished"

    # The failure does reach the consumer, as the wrapper's cause, but the law accepts only the source's own error.
    # Should the caller be able to say which errors count, or the check say that it couldn't judge this operator?
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/116
    @undecided
    Scenario: An error of the operator's own in place of the source's failure is reported
      Given the operator:
        """swift
        func relayedWrappingFailures(_ source: LifetimeProbeSource<Int>) -> AsyncThrowingStream<Int, any Error> {
            AsyncThrowingStream { continuation in
                let reader = Task {
                    do {
                        for try await element in source {
                            continuation.yield(element)
                        }
                        continuation.finish()
                    } catch {
                        continuation.finish(throwing: RelayError(cause: error))
                    }
                }
                continuation.onTermination = { _ in reader.cancel() }
            }
        }

        struct RelayError: Error {
            let cause: any Error
        }
        """
      And a source that yields "1, 2"
      When the operator is checked
      Then the check throws, naming these laws:
        | law                                               | tier   |
        | AsyncLifetime.failureReachesConsumerWithoutDemand | Strict |
      And the counterexample to "AsyncLifetime.failureReachesConsumerWithoutDemand" is "source = []; the operator threw RelayError(cause: the lifetime probe's upstream failure) instead of the upstream failure"

  Rule: An operator has 200 ms of the clock for each element, and must end when its source does

    Scenario: A pause of 150 ms for each element is short enough
      Given the operator:
        """swift
        func withAShortPause(_ source: LifetimeProbeSource<Int>, _ clock: LawClock) -> some AsyncSequence & Sendable {
            source.map { element in
                try await clock.sleep(for: .milliseconds(150))
                return element
            }
        }
        """
      And sources of 1 to 6 random numbers
      When the operator is checked
      Then the check throws nothing

    # This operator is correct, and the report itself says that one so slow is "out of its scope". Should the check fail
    # for it, take a longer allowance as an option, or say that it couldn't judge it?
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/116
    @undecided
    Scenario: A pause of a second for each element is reported as a hang
      Given the operator:
        """swift
        func slowed(_ source: LifetimeProbeSource<Int>, _ clock: LawClock) -> some AsyncSequence & Sendable {
            source.map { element in
                try await clock.sleep(for: .seconds(1))
                return element
            }
        }
        """
      And a source that yields "1"
      When the operator is checked
      Then the check throws, naming these laws:
        | law                                 | tier   |
        | AsyncLifetime.finishedStaysFinished | Strict |
      And the counterexample to "AsyncLifetime.finishedStaysFinished" mentions "hang: virtual time would pass its horizon of 0.401 seconds: the next sleeper wakes at 1.001 seconds"

    # The same question: this operator is correct, and never ends, because its timer doesn't.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/116
    @undecided
    Scenario: A timer that goes on after the source has ended is reported as a hang
      Given the operator:
        """swift
        func withAHeartbeat(_ source: LifetimeProbeSource<Int>, _ clock: LawClock) -> some AsyncSequence & Sendable {
            merge(source, AsyncTimerSequence(interval: .milliseconds(10), clock: clock).map { _ in 0 })
        }
        """
      And a source that yields "1, 2"
      When the operator is checked
      Then the check throws, naming these laws:
        | law                                 | tier   |
        | AsyncLifetime.finishedStaysFinished | Strict |
      And the counterexample to "AsyncLifetime.finishedStaysFinished" mentions "hang: virtual time would pass its horizon"

    # The same question: this operator is correct, and emits 10,001 elements for each one it reads.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/116
    @undecided
    Scenario: More than 10,000 elements in one trial is a failure
      Given the operator:
        """swift
        func repeatedManyTimes(_ source: LifetimeProbeSource<Int>) -> some AsyncSequence & Sendable {
            source.flatMap { element in
                Array(repeating: element, count: 10_001).async
            }
        }
        """
      And a source that yields "1"
      When the operator is checked
      Then the check throws, naming these laws:
        | law                                               | tier   |
        | AsyncLifetime.failureReachesConsumerWithoutDemand | Strict |
        | AsyncLifetime.finishedStaysFinished               | Strict |
      And the counterexample to "AsyncLifetime.finishedStaysFinished" is "source = [1]; the operator emitted more than 10000 elements without finishing, the law's cap; an operator that legitimately emits more is out of its scope"

    # Nothing stops this reader when the consumer leaves. With a debounce of 150 ms two laws say so. With 300 ms the
    # first element comes too late for them, so they judge nothing and pass. Should they wait longer, or say so?
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/205
    @undecided
    Scenario: A debounce of 300 ms leaks its reader unnoticed
      Given the operator:
        """swift
        struct DebouncedWithoutCleanup: AsyncSequence, Sendable {
            let source: LifetimeProbeSource<Int>
            let clock: LawClock

            func makeAsyncIterator() -> Iterator {
                let (stream, continuation) = AsyncThrowingStream<Int, any Error>.makeStream()
                let reader = Task { [source, clock] in
                    do {
                        for try await element in source.debounce(for: .milliseconds(300), clock: clock) {
                            continuation.yield(element)
                        }
                        continuation.finish()
                    } catch {
                        continuation.finish(throwing: error)
                    }
                }
                return Iterator(reader: reader, elements: stream.makeAsyncIterator())
            }

            struct Iterator: AsyncIteratorProtocol {
                let reader: Task<Void, Never>
                var elements: AsyncThrowingStream<Int, any Error>.AsyncIterator?

                mutating func next() async throws -> Int? {
                    do {
                        let element = try await withTaskCancellationHandler {
                            try await elements?.next()
                        } onCancel: { [reader] in
                            reader.cancel()
                        }
                        if element == nil {
                            elements = nil
                        }
                        return element
                    } catch {
                        elements = nil
                        throw error
                    }
                }
            }
        }
        """
      And sources of 1 to 6 random numbers
      When the operator is checked
      Then the check throws nothing
