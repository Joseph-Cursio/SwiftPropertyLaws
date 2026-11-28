import PropertyLawKit

/// Run one trial in virtual time. A run that deadlocks or would pass its
/// horizon is the operator hanging, and is reported as a violation that says
/// so; every other run error passes through. When `cancelled` was raised
/// first, the hang is a cancelled consumer whose `next()` never returned, an
/// operator fault rather than a limit of the law, and the message says so.
func runLifetimeTrial<Value: Sendable>(
    horizon: Swift.Duration,
    order: JobOrder,
    threading: ThreadingModel = .splitAtHops,
    cancelled: ConsumerSignal? = nil,
    _ body: @escaping @Sendable (VirtualClock) async throws -> Value
) async throws -> Value {
    do {
        return try await runInVirtualTime(horizon: horizon, order: order, threading: threading, body)
    } catch let error as VirtualTimeError {
        switch error {
        case .deadlock, .horizonExceeded, .stepLimitExceeded:
            if cancelled?.isRaised == true {
                throw LifetimeLawViolation(
                    description: "hang: the consumer was cancelled and its next() never returned, so the operator "
                        + "ignores cancellation (\(error))"
                )
            }
            if case .stepLimitExceeded = error {
                // A livelock, not a wait on the clock, so the allowance per
                // step says nothing about it.
                throw LifetimeLawViolation(description: "hang: \(error)")
            }
            throw LifetimeLawViolation(
                description: "hang: \(error) (the law allows \(lifetimeSlack) per step; an operator that "
                    + "needs longer, or whose output outlives its source, is out of its scope)"
            )

        case .escaped:
            throw LifetimeLawViolation(
                description: "escaped: \(error); the lifetime laws need the operator's work to stay in virtual time"
            )

        case .hookUnavailable, .foreignHookInstalled, .nestedRun:
            throw error
        }
    }
}
