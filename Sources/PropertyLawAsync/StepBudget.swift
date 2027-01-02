/// How many more jobs each phase of a run may run.
struct StepBudget {
    /// The phases that drain the queue.
    enum Phase {
        case drive, teardown
        /// Waiting for tasks left behind: part of teardown, whose allowance it
        /// shares.
        case leftovers
        case final
    }

    /// Why a drain of the queue ended.
    enum DrainEnd {
        /// The queue is empty: quiescence.
        case settled
        /// The phase's allowance ran out with jobs still pending.
        case stoppedAtLimit
    }

    /// How many jobs a run may run in all before its verdict, counted across
    /// every drain, so a run that settles in a loop is caught as well as one
    /// whose queue never empties. The most any lifetime-law trial over the real
    /// swift-async-algorithms operators has taken is 198, and this package's
    /// own tests stay under about 20,000.
    static let defaultDriveLimit = 1_000_000
    /// How many jobs teardown may run, all rounds together. The verdict is
    /// decided before teardown, so this only bounds the clean-up: a livelock
    /// that outlives the verdict is abandoned, not run forever.
    static let teardownLimit = 10_000
    /// How many jobs the run's last drain may run, apart from teardown's, so a
    /// job handed back before the registry forgot the run still runs after a
    /// teardown that used up its own allowance.
    static let finalDrainLimit = 1_000

    private var drive: Int
    private var teardown = Self.teardownLimit
    private var final = Self.finalDrainLimit

    init(drive: Int) {
        self.drive = drive
    }

    func left(for phase: Phase) -> Int {
        switch phase {
        case .drive: drive
        case .teardown, .leftovers: teardown
        case .final: final
        }
    }

    mutating func spend(on phase: Phase) {
        switch phase {
        case .drive: drive -= 1
        case .teardown, .leftovers: teardown -= 1
        case .final: final -= 1
        }
    }
}
