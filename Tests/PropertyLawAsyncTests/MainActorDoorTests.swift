@testable import PropertyLawAsync
import Testing

#if compiler(>=6.2)
private protocol Greeting {
    func greet() -> String
}

/// A type whose conformances hold only on `MainActor`.
@MainActor private final class Screen: @MainActor Greeting, @MainActor CustomStringConvertible {
    let description = "a screen"

    func greet() -> String { "hello" }
}

/// A value that `MainActor` has to clean up after, wherever it is let go.
@available(macOS 15.4, iOS 18.4, tvOS 18.4, watchOS 11.4, visionOS 2.4, *)
@MainActor private final class Model {
    nonisolated let element: Int
    nonisolated private let onDeinit: Latch

    nonisolated init(_ element: Int, onDeinit: Latch) {
        self.element = element
        self.onDeinit = onDeinit
    }

    isolated deinit {
        MainActor.preconditionIsolated()
        MainCounter.add()
        onDeinit.set()
    }
}
#endif

/// What counts as a trip to `MainActor`: a job sent there, and not a question
/// about its executor.
struct MainActorDoorTests {
    @Test func askingForTheExecutorIsNoTrip() async throws {
        let ended = try await verdict { _ in
            withExtendedLifetime(MainActor.sharedUnownedExecutor) { true }
        }
        #expect(ended == .success(true))
    }

    #if compiler(>=6.2)
    /// The runtime asks which executor is the main one, to see whether the
    /// conformance holds here.
    @Test func castingToAConformanceOfMainActorsIsNoTrip() async throws {
        let screen: any Sendable = await MainActor.run { Screen() }
        let ended = try await verdict { _ in
            (screen as? any Greeting)?.greet() == nil
        }
        #expect(ended == .success(true))
    }

    @Test func anOperatorThatDescribesAValueOfMainActorsPasses() async throws {
        let screen: any Sendable = await MainActor.run { Screen() }
        let failed = try await LifetimeLawResults.failures { source, _ in
            source.map { String(describing: screen).count + $0 }
        }
        #expect(failed.isEmpty, "\(failed)")
    }

    /// The last reference goes away in the run, and the runtime sends the
    /// `deinit` to `MainActor`. No task of the run goes there, and the operator
    /// could not wait for it.
    @Test func anOperatorWhoseValuesHaveAnIsolatedDeinitPasses() async throws {
        guard #available(macOS 15.4, iOS 18.4, tvOS 18.4, watchOS 11.4, visionOS 2.4, *) else { return }
        let onDeinit = Latch()
        let failed = try await LifetimeLawResults.failures { source, _ in
            source.map { Model($0, onDeinit: onDeinit) }.map(\.element)
        }
        #expect(failed.isEmpty, "\(failed)")
        #expect(try await onDeinit.isSet(within: patience))
    }
    #endif

    /// The jobs pass through the stand-in and run on the real executor, or
    /// `MainActor`'s own check would stop the process.
    @Test(.enabled(if: GlobalEnqueueHook.runtimeTellsOfMainActor))
    func aTripStillEndsOnTheRealMainActor() async throws {
        let arrived = Latch()
        let ended = try await verdict { _ in
            Task { @MainActor in
                MainActor.preconditionIsolated()
                await yieldAndRest()
                MainActor.preconditionIsolated()
                arrived.set()
            }
            return 1
        }
        #expect(ended == .failure(.escaped(at: .zero, evidence: .wentToMainActor)))
        #expect(try await arrived.isSet(within: patience))
    }
}
