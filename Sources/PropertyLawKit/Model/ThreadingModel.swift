/// Whether a virtual-time run treats a hop to the generic executor as a
/// scheduling point.
///
/// Only laws that run in virtual time honour it: today
/// `checkTimedAsyncSequencePropertyLaws` and `checkAsyncLifetimePropertyLaws`.
/// Every other law ignores it and records the same fingerprint and failure
/// text as under ``splitAtHops``. `withJobOrders` takes one too, for a test of
/// your own.
///
/// **What a hop is.** After an `await`, a nonisolated async function (one not
/// marked `nonisolated(nonsending)`, and not in a module built with
/// `NonisolatedNonsendingByDefault`) returns to the generic executor. On the
/// real runtime that hop is usually free, because the task is already running
/// there, so the function carries straight on. A virtual-time run executes
/// every job on one thread, under its scheduler's own executor identity, so
/// the runtime sees a hop to a different executor and pauses the task there.
/// Under ``splitAtHops`` the rest of the function joins the queue as a new
/// job; under ``singleThreaded`` it runs on at once, ahead of the queue.
///
/// **Why splitting is the default.** Those extra scheduling points stand in for
/// parallel threads. On the real runtime, another task running on another
/// thread can act at exactly the point where a task crosses a hop. The
/// scheduler can only interleave jobs, so the hop is where it lets another
/// task in. This is how seeded runs caught a real race in supabase-swift
/// (PR 1428): a task yielded its first event and set the stream's
/// `onTermination` only after one more `await`, and a consumer that left in
/// between leaked the upstream. On the real multi-threaded runtime the
/// unfixed code leaks too. Under ``singleThreaded`` the window never opens and
/// the bug is not found.
///
/// **When to choose ``singleThreaded``.** When the code under test only ever
/// runs with one thread, a failure that needs a parallel thread is not one it
/// can have, and ``singleThreaded`` stops reporting it. Choose it also to sort
/// a failure found under ``splitAtHops``:
/// one that remains under ``singleThreaded`` needs no parallel thread, only an
/// interleaving at explicit suspensions. Explicit suspensions such as
/// `Task.yield()`, sleeps on the clock and continuations are scheduling points
/// under both values, and so is entering an actor from nonisolated code (on the
/// real runtime, entering an idle actor from the generic executor is usually
/// free; the scheduler does not model that). Only the hop back to the generic
/// executor differs.
///
/// **What entering an actor doesn't do.** Other tasks can run before the call
/// does its work, but the call has taken its place at that actor by then. So
/// under both values a task that gets there later never goes ahead of it, such
/// as one started on the line before, which has not begun. On real threads it
/// can. And a call straight from one actor to another that is idle is no
/// scheduling point.
///
/// **Fewer hops with `nonisolated(nonsending)`.** Code built with the
/// `NonisolatedNonsendingByDefault` upcoming feature (or functions marked
/// `nonisolated(nonsending)`) runs on the caller's executor and does not hop
/// back to the generic one, so splitting adds fewer scheduling points there.
/// Only functions that are `@concurrent`, or are nonisolated without that
/// feature, hop.
///
/// **Not checked.** Nobody has shown that every order splitting produces is one
/// that parallel threads could also produce. A failure found only under
/// ``splitAtHops`` is a lead to confirm on the real runtime, not a proof.
///
/// The value is part of the replay fingerprint (`Environment.threading`):
/// the same seed runs different jobs under each value, so it must match under
/// every `EnvironmentRelaxation`.
///
/// A struct rather than an enum, so a later value is an addition, not a
/// source break for code that switches over the cases.
public struct ThreadingModel: Sendable, Hashable, CustomStringConvertible {
    private enum Kind: Sendable, Hashable {
        case splitAtHops
        case singleThreaded
    }

    private let kind: Kind

    private init(_ kind: Kind) {
        self.kind = kind
    }

    /// Each hop to the generic executor is a scheduling point, standing in for
    /// a parallel thread acting there. The default, and how every virtual-time
    /// run behaved before this option existed.
    public static let splitAtHops = Self(.splitAtHops)

    /// Hops to the generic executor are free, as on the real runtime when the
    /// task is already there, so only explicit suspensions are scheduling
    /// points.
    public static let singleThreaded = Self(.singleThreaded)

    /// For display: `"split-at-hops"` or `"single-threaded"`. Not stable; the
    /// fingerprint uses ``identifier``.
    public var description: String {
        switch kind {
        case .splitAtHops: return "split-at-hops"
        case .singleThreaded: return "single-threaded"
        }
    }

    /// The stable name recorded in `Environment.threading`: `nil` for
    /// ``splitAtHops``, so fingerprints stored before the option existed still
    /// match, and `"single-threaded"` for ``singleThreaded``.
    public var identifier: String? {
        switch kind {
        case .splitAtHops: return nil
        case .singleThreaded: return "single-threaded"
        }
    }
}
