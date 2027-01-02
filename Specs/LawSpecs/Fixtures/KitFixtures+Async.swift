import AsyncAlgorithms
import PropertyLawAsync

// Operators that pass their source's elements on from a task of their own.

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

// Operators that emit a first element of their own, 0, and set up their cleanup around it.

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

/// Nonisolated and async, so its caller hops back to the generic executor after it. It never waits for anything.
@inline(never)
// swiftlint:disable:next async_without_await - being async is the point: the call is the hop
func noteTheStart() async {
    // Nothing to do.
}

// Operators that read their source as the consumer asks.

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

func firstOnly(_ source: LifetimeProbeSource<Int>) -> some AsyncSequence & Sendable {
    source.prefix(1)
}

func withAShortPause(_ source: LifetimeProbeSource<Int>, _ clock: LawClock) -> some AsyncSequence & Sendable {
    source.map { element in
        try await clock.sleep(for: .milliseconds(150))
        return element
    }
}

func slowed(_ source: LifetimeProbeSource<Int>, _ clock: LawClock) -> some AsyncSequence & Sendable {
    source.map { element in
        try await clock.sleep(for: .seconds(1))
        return element
    }
}

func withAHeartbeat(_ source: LifetimeProbeSource<Int>, _ clock: LawClock) -> some AsyncSequence & Sendable {
    merge(source, AsyncTimerSequence(interval: .milliseconds(10), clock: clock).map { _ in 0 })
}

func repeatedManyTimes(_ source: LifetimeProbeSource<Int>) -> some AsyncSequence & Sendable {
    source.flatMap { element in
        Array(repeating: element, count: 10_001).async
    }
}

// Operators whose work leaves the simulated clock, and one whose work doesn't.

func passedThroughTheMainActor(_ source: LifetimeProbeSource<Int>) -> some AsyncSequence & Sendable {
    source.map { element in
        await MainActor.run { element }
    }
}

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

func withARealPause(_ source: LifetimeProbeSource<Int>) -> some AsyncSequence & Sendable {
    source.map { element in
        try await Task.sleep(for: .seconds(60))
        return element
    }
}

func withWorkLeftBehind(_ source: LifetimeProbeSource<Int>) -> some AsyncSequence & Sendable {
    source.map { element in
        Task {
            try? await Task.sleep(for: .milliseconds(10))
        }
        return element
    }
}

func withALongPauseLeftBehind(_ source: LifetimeProbeSource<Int>) -> some AsyncSequence & Sendable {
    source.map { element in
        Task {
            try? await Task.sleep(for: .seconds(60))
        }
        return element
    }
}

// An operator that stops its reader when it is cancelled, but not when the consumer only leaves.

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

/// The operators of the features about async laws.
extension KitFixtures {
    static let forAsync = [
        OperatorFixture("relayed") { source, _ in relayed(source) },
        OperatorFixture("largeOnly") { source, _ in largeOnly(source) },
        OperatorFixture("relayedWithoutCleanup") { source, _ in relayedWithoutCleanup(source) },
        OperatorFixture("relayedHidingFailures") { source, _ in relayedHidingFailures(source) },
        OperatorFixture("relayedWrappingFailures") { source, _ in relayedWrappingFailures(source) },
        OperatorFixture("relayedWithoutEnd") { source, _ in relayedWithoutEnd(source) },
        OperatorFixture("greetedThenCleanedUp") { source, _ in greetedThenCleanedUp(source) },
        OperatorFixture("cleanedUpThenGreeted") { source, _ in cleanedUpThenGreeted(source) },
        OperatorFixture("greetedThenNoted") { source, _ in greetedThenNoted(source) },
        OperatorFixture("StartsOver") { source, _ in StartsOver(source: source) },
        OperatorFixture("ReadsInATask") { source, _ in ReadsInATask(source: source) },
        OperatorFixture("firstOnly") { source, _ in firstOnly(source) },
        OperatorFixture("withAShortPause") { source, clock in withAShortPause(source, clock) },
        OperatorFixture("slowed") { source, clock in slowed(source, clock) },
        OperatorFixture("DebouncedWithoutCleanup") { source, clock in
            DebouncedWithoutCleanup(source: source, clock: clock)
        },
        OperatorFixture("withAHeartbeat") { source, clock in withAHeartbeat(source, clock) },
        OperatorFixture("repeatedManyTimes") { source, _ in repeatedManyTimes(source) },
        OperatorFixture("passedThroughTheMainActor", comesBack: true) { source, _ in
            passedThroughTheMainActor(source)
        },
        OperatorFixture("passedThroughAnActor") { source, _ in passedThroughAnActor(source) },
        OperatorFixture("withARealPause") { source, _ in withARealPause(source) },
        OperatorFixture("withWorkLeftBehind", comesBack: true) { source, _ in withWorkLeftBehind(source) },
        OperatorFixture("withALongPauseLeftBehind") { source, _ in withALongPauseLeftBehind(source) },
    ]
}
