import Foundation
@testable import PropertyLawAsync
import PropertyLawKit
import Testing

/// Which allowance was in force each time something was drawn.
private final class AllowanceLog: @unchecked Sendable {
    private let lock = NSLock()
    private var allowances: [LeftoverAllowance] = []
    private var missing = false

    /// One entry for each draw, `nil` where there was no allowance.
    var seen: [ObjectIdentifier?] {
        lock.lock()
        defer { lock.unlock() }
        return allowances.map { ObjectIdentifier($0) } + (missing ? [nil] : [])
    }

    /// Keeps the allowance alive, so that no other gets its address.
    func record(_ allowance: LeftoverAllowance?) {
        lock.lock()
        if let allowance {
            allowances.append(allowance)
        } else {
            missing = true
        }
        lock.unlock()
    }
}

/// What the lifetime laws make of an operator that leaves a task behind for
/// each element.
struct LeftoverLawTests {
    /// Real work left behind fails the laws as an escape. A law that misses it
    /// in every trial, because the machine is busy, passes, so the check runs
    /// again until ``patience`` runs out.
    @Test func anOperatorThatLeavesRealWorkBehindFailsAsAnEscape() async throws {
        let giveUp = ContinuousClock.now.advanced(by: patience)
        var failed: [AsyncLifetimeLaw: String] = [:]
        repeat {
            failed = try await LifetimeLawResults.failures { source, _ in
                source.map { element in
                    Task {
                        await pauseOutside(milliseconds: 2)
                    }
                    return element
                }
            }
        } while failed.count < AsyncLifetimeLaw.allCases.count && ContinuousClock.now < giveUp
        #expect(failed.count == AsyncLifetimeLaw.allCases.count)
        for (law, counterexample) in failed {
            #expect(counterexample.contains("escaped:"), "\(law): \(counterexample)")
        }
    }

    /// A task left parked is not an escape, and the laws don't judge it. All
    /// the trials of the check wait for such tasks out of one allowance: the
    /// first trial here uses it up, and the others wait for nothing.
    @Test func theTrialsOfACheckShareOneAllowance() async throws {
        let allowance = LeftoverAllowance(.milliseconds(5))
        let lot = ParkingLot()
        let failed = try await LeftoverAllowance.$current.withValue(allowance) {
            try await LifetimeLawResults.failures { source, _ in
                source.map { element in
                    Task {
                        await lot.park()
                    }
                    return element
                }
            }
        }
        lot.open()
        #expect(failed.isEmpty, "\(failed)")
        #expect(allowance.remaining(.forASign) == .zero)
        #expect(allowance.waits(.forASign) == 1)
    }

    /// The first law to see the operator escape runs it many times over to shrink
    /// the counterexample. None of that is taken from the allowance, here a
    /// small one, so the later laws still see it. As above, a law may miss it on
    /// a busy machine, and such a wait does count.
    @Test func anEscapeThatIsFoundLeavesTheAllowanceToTheOtherLaws() async throws {
        let giveUp = ContinuousClock.now.advanced(by: patience)
        var failed: [AsyncLifetimeLaw: String] = [:]
        repeat {
            failed = try await LeftoverAllowance.$current.withValue(LeftoverAllowance(.milliseconds(100))) {
                try await LifetimeLawResults.failures { source, _ in
                    source.map { element in
                        Task {
                            await pauseOutside(milliseconds: 20)
                        }
                        return element
                    }
                }
            }
        } while failed.count < AsyncLifetimeLaw.allCases.count && ContinuousClock.now < giveUp
        #expect(failed.count == AsyncLifetimeLaw.allCases.count)
    }

    /// Without an allowance set around it, each check makes one of its own,
    /// which ends with the check. The generator runs inside it.
    @Test func eachCheckSetsAnAllowance() async throws {
        let log = AllowanceLog()
        let generator = LifetimeLawResults.samples.map { value -> [Int] in
            log.record(LeftoverAllowance.current)
            return value
        }
        let options = LawCheckOptions(budget: .custom(trials: 1))
        _ = try await checkAsyncLifetimePropertyLaws(for: [Int].self, using: generator, options: options) { source, _ in
            source
        }
        _ = try await checkTimedAsyncSequencePropertyLaws(for: [Int].self, using: generator, options: options)
        #expect(log.seen.count >= 9)
        #expect(!log.seen.contains(nil), "a law ran without an allowance")
        #expect(Set(log.seen.compactMap(\.self)).count == 2, "the laws of a check did not share one allowance")
        #expect(LeftoverAllowance.current == nil)
    }
}
