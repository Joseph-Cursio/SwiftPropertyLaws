/// The carrier whose `checkEveryCarrier` suite is running, for its checks' warnings to name.
///
/// A task-local and not an option, because a suite may give a check options of
/// its own. A check in a detached task doesn't see it. Swift Testing prints that
/// check's warning under no test (before Swift 6.3, as an error), so the walk
/// still reports the failure to the test.
enum CarrierWalk {
    /// An inner walk's carrier follows the outer one's: `outer=1 — inner=2`.
    @TaskLocal static var carrier: String?

    static func path(to carrier: String) -> String {
        Self.carrier.map { "\($0) — \(carrier)" } ?? carrier
    }
}
