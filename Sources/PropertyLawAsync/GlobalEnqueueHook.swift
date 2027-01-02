import Foundation

/// The Swift runtime's global-executor enqueue hook, installed while any
/// virtual-time run is active and removed when the last one ends.
///
/// **Why a runtime hook at all.** A virtual-time run has to own every job of
/// the code under test, and that code spawns tasks of its own: `debounce`
/// runs its machinery in an unstructured `Task {}`. A task-executor
/// preference would be the scoped way to capture them, but an unstructured
/// task does not inherit one — measured on Swift 6.4: a `Task {}`, a
/// `Task.detached` and the group children of either all run on the global
/// executor, and only structured children of the preferring task stay put.
/// The global enqueue hook is the one interception point that sees them. It
/// is reached by symbol lookup, exactly as swift-concurrency-extras'
/// `withMainSerialExecutor` reaches it.
///
/// **Why it does not serialise the process.** That function sends *every*
/// global job to the main thread. This hook diverts only jobs enqueued from
/// a virtual-time scheduler's own thread and hands the rest to the runtime
/// untouched, so tests running alongside keep their concurrency. The one
/// exception is a task of a live run enqueued from another thread: that is
/// work coming back after escaping its run, and ``RunRegistry`` returns it to
/// the run, which reports the escape.
///
/// **`MainActor`.** Work that goes there never passes the enqueue hook. The
/// runtime has a second one, called whenever something asks for the main
/// executor, and this fills that too while a run is active. A run's own task is
/// given a stand-in, which tells the run when a job is sent there
/// (``MainActorDoor``). Some runtimes don't have it (Swift 6.0's on Linux), it
/// isn't used before macOS 15 and iOS 18, and something else may be using it.
/// Then runs go on without it, and see such a task only when it comes back or is
/// still away at the end.
///
/// Another hook already in the enqueue slot is refused rather than replaced: taking
/// it would silently change scheduling for whoever installed it.
final class GlobalEnqueueHook: @unchecked Sendable {
    typealias Original = @convention(thin) (UnownedJob) -> Void
    typealias Hook = @convention(thin) (UnownedJob, Original) -> Void

    typealias MainExecutorOriginal = @convention(thin) () -> UnownedSerialExecutor
    typealias MainExecutorHook = @convention(thin) (MainExecutorOriginal) -> UnownedSerialExecutor

    static let shared = GlobalEnqueueHook(slot: runtimeSlot, mainExecutorSlot: runtimeMainExecutorSlot)

    nonisolated(unsafe) private static let runtimeSlot: UnsafeMutablePointer<Hook?>? =
        dlsym(dlopen(nil, RTLD_NOW), "swift_task_enqueueGlobal_hook")?
            .assumingMemoryBound(to: Hook?.self)

    nonisolated(unsafe) private static let runtimeMainExecutorSlot: UnsafeMutablePointer<MainExecutorHook?>? =
        mayUseAStandIn
            ? dlsym(dlopen(nil, RTLD_NOW), "swift_task_getMainExecutor_hook")?
                .assumingMemoryBound(to: MainExecutorHook?.self)
            : nil

    /// Whether the runtime, when a check finds another executor than it expects,
    /// asks the expected one. Where it doesn't, an actor that keeps the stand-in
    /// would stop the process at its first check (``MainActorDoor``).
    private static var mayUseAStandIn: Bool {
        if #available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *) { return true }
        return false
    }

    /// Whether runs can see a task go to `MainActor`, or only come back.
    static var runtimeTellsOfMainActor: Bool { runtimeMainExecutorSlot != nil }

    nonisolated(unsafe) private let slot: UnsafeMutablePointer<Hook?>?
    nonisolated(unsafe) private let mainExecutorSlot: UnsafeMutablePointer<MainExecutorHook?>?
    private let lock = NSLock()
    private var activeRuns = 0
    private var installedBits: UInt = 0
    /// What this put in the main executor's slot, or `nil` if it put nothing.
    private var installedMainExecutorBits: UInt?

    /// - Parameters:
    ///   - slot: where the hook lives. The runtime's own for ``shared``;
    ///     tests pass one of their own so they can exercise the refusal and
    ///     reference counting without touching the process.
    ///   - mainExecutorSlot: the same for the main executor's hook, which a
    ///     run can do without.
    init(
        slot: UnsafeMutablePointer<Hook?>?,
        mainExecutorSlot: UnsafeMutablePointer<MainExecutorHook?>? = nil
    ) {
        self.slot = slot
        self.mainExecutorSlot = mainExecutorSlot
    }

    var isInstalled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return activeRuns > 0
    }

    /// Whether the slot still holds this hook. False once anything else has
    /// replaced it, at which point a run can no longer trust an empty queue.
    var isIntact: Bool {
        lock.lock()
        defer { lock.unlock() }
        guard let slot, activeRuns > 0 else { return false }
        return Self.bits(of: slot) == installedBits
    }

    func acquire() throws {
        lock.lock()
        defer { lock.unlock() }
        guard let slot else { throw VirtualTimeError.hookUnavailable }
        if activeRuns == 0 {
            guard slot.pointee == nil else { throw VirtualTimeError.foreignHookInstalled }
            slot.pointee = { job, original in
                if let scheduler = VirtualTimeScheduler.current {
                    scheduler.divert(job)
                } else if !RunRegistry.shared.returnToOwner(job) {
                    original(job)
                }
            }
            installedBits = Self.bits(of: slot)
            fillMainExecutorSlot()
        } else if Self.bits(of: slot) != installedBits {
            throw VirtualTimeError.foreignHookInstalled
        }
        activeRuns += 1
    }

    func release() {
        lock.lock()
        defer { lock.unlock() }
        activeRuns -= 1
        // Only take out what this put in: a hook installed over this one
        // belongs to someone else, who will restore the slot themselves.
        if activeRuns == 0, let slot, Self.bits(of: slot) == installedBits {
            slot.pointee = nil
        }
        if activeRuns == 0, let mainExecutorSlot, let installed = installedMainExecutorBits {
            if Self.bits(of: mainExecutorSlot) == installed {
                mainExecutorSlot.pointee = nil
            }
            installedMainExecutorBits = nil
        }
    }

    /// Called with the lock held, by the first run. Leaves a hook that is
    /// already there alone.
    private func fillMainExecutorSlot() {
        guard let mainExecutorSlot, mainExecutorSlot.pointee == nil else { return }
        mainExecutorSlot.pointee = { original in
            guard let run = VirtualTimeScheduler.current, run.isRunningItsOwnTask else { return original() }
            // Once the task is on its way, its token can't be read.
            run.noteRunningTask()
            return MainActorDoor.shared.asUnownedSerialExecutor()
        }
        installedMainExecutorBits = Self.bits(of: mainExecutorSlot)
    }

    /// The slot's raw contents. Thin function values have no `==`, and the
    /// question is only ever "is this still the pointer that was stored?".
    private static func bits<Function>(of slot: UnsafeMutablePointer<Function?>) -> UInt {
        UnsafeRawPointer(slot).load(as: UInt.self)
    }
}
