@testable import PropertyLawAsync

/// How a run ended: its value, or the scheduler's error.
func verdict<Value: Sendable>(
    order: JobOrder = .fifo,
    stepLimit: Int = StepBudget.defaultDriveLimit,
    graceWindow: Duration = VirtualTimeScheduler.defaultGraceWindow,
    report: RunReport? = nil,
    _ body: @escaping @Sendable (VirtualClock) async throws -> Value
) async throws -> Result<Value, VirtualTimeError> {
    do {
        return .success(
            try await runInVirtualTime(
                order: order, stepLimit: stepLimit, graceWindow: graceWindow, report: report, body
            )
        )
    } catch let error as VirtualTimeError {
        return .failure(error)
    }
}

/// The verdict of a run whose work escapes and comes back within the grace
/// window. The trip back can take longer than the window: under heavy load
/// (measured at a load average of 160: p99 40 ms, worst 98 ms), and for
/// seconds when other tests in the process hold every pool thread (see
/// ``patience``). The run then reports a deadlock. An escape's kind does not
/// depend on timing, so a deadlock is run again until ``patience`` runs out.
///
/// With `leftBehind`, the body returns without waiting for its work, and a run
/// that misses the trip back keeps the body's result. So a success is run
/// again as well.
func escapingVerdict<Value: Sendable>(
    leftBehind: Bool = false,
    _ body: @escaping @Sendable (VirtualClock) async throws -> Value
) async throws -> Result<Value, VirtualTimeError> {
    let giveUp = ContinuousClock.now.advanced(by: patience)
    while true {
        let ended = try await verdict(body)
        let missed = switch ended {
        case .failure(.deadlock): true
        case .success: leftBehind
        case .failure: false
        }
        if !missed || ContinuousClock.now >= giveUp {
            return ended
        }
    }
}
