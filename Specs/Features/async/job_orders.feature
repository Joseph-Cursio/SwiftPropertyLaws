Feature: Finding races with seeded job orders
  A race shows only when tasks run in one order and not another. The lifetime laws run an operator's tasks one job at a
  time, by default in the order they became ready. With the option `scheduling: .seeded` each trial picks its own order
  at random, from the run's seed, so a race can be found and then replayed (docs/releases/v4.14.0.md).

  # `greetedThenCleanedUp` has the race: a consumer that takes the 0 and leaves before the second task has run finds no
  # cleanup to call, so the reader is never stopped. Which seed finds a race depends on the compiler, so these scenarios
  # never say which one did. Each run makes 100 trials. The sources finish rather than fail, because a plain
  # AsyncThrowingStream can break another law when its source fails: see lifetime.feature.

  Rule: The default order can miss a race that seeded orders find

    Scenario: The default order passes an operator with a race
      Given the operator:
        """swift
        func greetedThenCleanedUp(_ source: LifetimeProbeSource<Int>) -> AsyncThrowingStream<Int, any Error> {
            let (stream, continuation) = AsyncThrowingStream<Int, any Error>.makeStream()
            let reader = Task {
                continuation.yield(0)
                do {
                    for try await element in source {
                        continuation.yield(element)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            Task {
                continuation.onTermination = { _ in reader.cancel() }
            }
            return stream
        }
        """
      And a source that yields "1, 2"
      When the operator is checked with each seed from 1 to 10
      Then no run fails

    Scenario: Seeded orders find it
      Given the operator:
        """swift
        func greetedThenCleanedUp(_ source: LifetimeProbeSource<Int>) -> AsyncThrowingStream<Int, any Error> {
            let (stream, continuation) = AsyncThrowingStream<Int, any Error>.makeStream()
            let reader = Task {
                continuation.yield(0)
                do {
                    for try await element in source {
                        continuation.yield(element)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            Task {
                continuation.onTermination = { _ in reader.cancel() }
            }
            return stream
        }
        """
      And a source that yields "1, 2"
      And the option scheduling is ".seeded"
      When the operator is checked with each seed from 1 to 10
      Then some runs fail, between them for just these laws:
        | law                                                   |
        | AsyncLifetime.releasesUpstreamWhenConsumerLeaves      |
        | AsyncLifetime.releasesUpstreamWhenSequenceDroppedLast |

    Scenario: With the race fixed, no seeded order fails
      Given the operator:
        """swift
        func cleanedUpThenGreeted(_ source: LifetimeProbeSource<Int>) -> AsyncThrowingStream<Int, any Error> {
            let (stream, continuation) = AsyncThrowingStream<Int, any Error>.makeStream()
            let reader = Task {
                continuation.yield(0)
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
            return stream
        }
        """
      And a source that yields "1, 2"
      And the option scheduling is ".seeded"
      When the operator is checked with each seed from 1 to 10
      Then no run fails

  Rule: A failure found with a seed can be replayed

    Scenario: The report says how the jobs were ordered
      Given the operator:
        """swift
        func greetedThenCleanedUp(_ source: LifetimeProbeSource<Int>) -> AsyncThrowingStream<Int, any Error> {
            let (stream, continuation) = AsyncThrowingStream<Int, any Error>.makeStream()
            let reader = Task {
                continuation.yield(0)
                do {
                    for try await element in source {
                        continuation.yield(element)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            Task {
                continuation.onTermination = { _ in reader.cancel() }
            }
            return stream
        }
        """
      And a source that yields "1, 2"
      And the option scheduling is ".seeded"
      When the operator is checked with each seed from 1 to 10
      Then the report of the first run that failed mentions "were never released; schedule seed "
      And the report of the first run that failed mentions "(scheduling: seeded/1"

    Scenario: The same seed and options fail again in the same way
      Given the operator:
        """swift
        func greetedThenCleanedUp(_ source: LifetimeProbeSource<Int>) -> AsyncThrowingStream<Int, any Error> {
            let (stream, continuation) = AsyncThrowingStream<Int, any Error>.makeStream()
            let reader = Task {
                continuation.yield(0)
                do {
                    for try await element in source {
                        continuation.yield(element)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            Task {
                continuation.onTermination = { _ in reader.cancel() }
            }
            return stream
        }
        """
      And a source that yields "1, 2"
      And the option scheduling is ".seeded"
      When the operator is checked with each seed from 1 to 10
      And the first run that failed is replayed
      Then the replay fails at the same trial, with the same counterexample

    # Without this, the replay would run the default order, pass, and seem to say that the race is gone.
    Scenario: A replay that forgets the option is refused
      Given the operator:
        """swift
        func greetedThenCleanedUp(_ source: LifetimeProbeSource<Int>) -> AsyncThrowingStream<Int, any Error> {
            let (stream, continuation) = AsyncThrowingStream<Int, any Error>.makeStream()
            let reader = Task {
                continuation.yield(0)
                do {
                    for try await element in source {
                        continuation.yield(element)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            Task {
                continuation.onTermination = { _ in reader.cancel() }
            }
            return stream
        }
        """
      And a source that yields "1, 2"
      And the option scheduling is ".seeded"
      When the operator is checked with each seed from 1 to 10
      And the first run that failed is replayed with scheduling ".fifo"
      Then the replay is refused, because it runs in another environment

  Rule: By default another task may also run where a task returns from an `await` that never waited

    # `noteTheStart` is a nonisolated async function that returns at once. On real threads the task carries straight on,
    # but a consumer on another thread can act at that moment. `threading: .splitAtHops`, the default, stands in for that
    # thread. `.singleThreaded` leaves it out.

    Scenario: The default lets the consumer leave at that point
      Given the operator:
        """swift
        func greetedThenNoted(_ source: LifetimeProbeSource<Int>) -> AsyncThrowingStream<Int, any Error> {
            AsyncThrowingStream { continuation in
                Task {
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
                    continuation.yield(0)
                    await noteTheStart()
                    continuation.onTermination = { _ in reader.cancel() }
                }
            }
        }
        """
      And a source that yields "1, 2"
      And the option scheduling is ".seeded"
      When the operator is checked with each seed from 1 to 10
      Then some runs fail, between them for just these laws:
        | law                                                   |
        | AsyncLifetime.releasesUpstreamWhenConsumerLeaves      |
        | AsyncLifetime.releasesUpstreamWhenSequenceDroppedLast |

    Scenario: With one thread the consumer can't leave there
      Given the operator:
        """swift
        func greetedThenNoted(_ source: LifetimeProbeSource<Int>) -> AsyncThrowingStream<Int, any Error> {
            AsyncThrowingStream { continuation in
                Task {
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
                    continuation.yield(0)
                    await noteTheStart()
                    continuation.onTermination = { _ in reader.cancel() }
                }
            }
        }
        """
      And a source that yields "1, 2"
      And the option scheduling is ".seeded"
      And the option threading is ".singleThreaded"
      When the operator is checked with each seed from 1 to 10
      Then no run fails

    Scenario: A race that needs only one thread is still found with one
      Given the operator:
        """swift
        func greetedThenCleanedUp(_ source: LifetimeProbeSource<Int>) -> AsyncThrowingStream<Int, any Error> {
            let (stream, continuation) = AsyncThrowingStream<Int, any Error>.makeStream()
            let reader = Task {
                continuation.yield(0)
                do {
                    for try await element in source {
                        continuation.yield(element)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            Task {
                continuation.onTermination = { _ in reader.cancel() }
            }
            return stream
        }
        """
      And a source that yields "1, 2"
      And the option scheduling is ".seeded"
      And the option threading is ".singleThreaded"
      When the operator is checked with each seed from 1 to 10
      Then some runs fail, between them for just these laws:
        | law                                                   |
        | AsyncLifetime.releasesUpstreamWhenConsumerLeaves      |
        | AsyncLifetime.releasesUpstreamWhenSequenceDroppedLast |
      And the report of the first run that failed mentions "threading: single-threaded"
