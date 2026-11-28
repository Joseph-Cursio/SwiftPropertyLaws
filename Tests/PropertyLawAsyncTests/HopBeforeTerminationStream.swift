import PropertyLawAsync

/// A planted race in the shape of supabase-swift PR 1428, with its fixed twin.
///
/// The operator registers with its upstream (a pump task iterating the
/// source), yields a first event of its own, as supabase's `AuthClient` yields
/// `.initialSession`, then awaits a nonisolated async function, and only after
/// that sets the stream's `onTermination`, which stops the pump. A consumer
/// that takes the first event and drops its iterator in between terminates the
/// stream while no handler is set. The handler set afterwards never runs, so
/// the pump keeps the upstream iterator for good.
///
/// The only scheduling point between the yield and the handler is the hop back
/// to the generic executor around ``hopToTheGenericExecutor()``. On the real
/// runtime that hop is free, but another thread can run the consumer at that
/// moment. Under `ThreadingModel.splitAtHops` the hop becomes a job boundary, so
/// a seeded order can run the consumer there. Under `.singleThreaded` the
/// registration task runs on from the yield to the handler with no other job
/// in between, and no order opens the window. The fixed twin sets the handler
/// before it yields.
///
/// The stream is throwing and passes the upstream's failure on, so the fixed
/// twin passes every lifetime law, not only the release laws. Its iterator
/// stays finished once it has returned `nil` or thrown: `AsyncThrowingStream`
/// itself throws its failure a second time when the consumer was already
/// waiting in `next()` as `finish(throwing:)` was called (seen on the real
/// runtime with Swift 6.4), which `finishedStaysFinished` would report.
struct HopBeforeTerminationStream: AsyncSequence, Sendable {
    typealias Element = Int

    /// The event the registration task yields before anything from upstream.
    static let initialEvent = 0

    private let stream: AsyncThrowingStream<Int, Error>

    private init(_ stream: AsyncThrowingStream<Int, Error>) {
        self.stream = stream
    }

    func makeAsyncIterator() -> Iterator {
        Iterator(base: stream.makeAsyncIterator())
    }

    struct Iterator: AsyncIteratorProtocol {
        /// `nil` once the stream has finished or failed.
        var base: AsyncThrowingStream<Int, Error>.Iterator?

        mutating func next() async throws -> Int? {
            do {
                if let element = try await base?.next() {
                    return element
                }
                base = nil
                return nil
            } catch {
                base = nil
                throw error
            }
        }
    }

    static func make(over source: LifetimeProbeSource<Int>, fixed: Bool) -> Self {
        Self(makeStream(over: source, fixed: fixed))
    }

    private static func makeStream(
        over source: LifetimeProbeSource<Int>,
        fixed: Bool
    ) -> AsyncThrowingStream<Int, Error> {
        AsyncThrowingStream { continuation in
            Task {
                let pump = Task {
                    var iterator = source.makeAsyncIterator()
                    do {
                        while let element = try await iterator.next() {
                            continuation.yield(element)
                        }
                        continuation.finish()
                    } catch {
                        continuation.finish(throwing: error)
                    }
                }
                if fixed {
                    continuation.onTermination = { _ in pump.cancel() }
                }
                continuation.yield(initialEvent)
                await hopToTheGenericExecutor()
                if !fixed {
                    continuation.onTermination = { _ in pump.cancel() }
                }
            }
        }
    }
}

/// A nonisolated async function that does nothing but run on the generic
/// executor, standing in for the `await` supabase's registration task makes
/// after its yield.
/// Kept out of line so the call, and its hop, stay in the caller. The test
/// target is built without `NonisolatedNonsendingByDefault`, so this hops;
/// under that feature it would need `@concurrent`.
@inline(never)
// swiftlint:disable:next async_without_await - being async is the point: the call and return are the hop
func hopToTheGenericExecutor() async {
    // Nothing to do: the hop is the whole effect.
}
