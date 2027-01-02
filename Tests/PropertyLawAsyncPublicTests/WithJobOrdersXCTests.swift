import PropertyLawAsync
import XCTest

/// The same from XCTest.
final class WithJobOrdersXCTests: XCTestCase {
    private struct StillSignedIn: Error {}

    private static func nameAfterSigningOut(_ clock: LawClock) async -> String? {
        let session = Session()
        async let signOut: Void = session.signOut()
        async let refresh: Void = session.refresh {
            try? await clock.sleep(for: .seconds(1))
            return "Ada"
        }
        _ = await (signOut, refresh)
        return await session.name
    }

    func testAPassingTest() async throws {
        try await withJobOrders(seeds: 20) { clock in
            let start = clock.now
            try await clock.sleep(for: .seconds(3_600))
            XCTAssertEqual(start.duration(to: clock.now), .seconds(3_600))
        }
    }

    func testAnErrorLeadsToTheSeed() async {
        do {
            try await withJobOrders { clock in
                if await Self.nameAfterSigningOut(clock) != nil { throw StillSignedIn() }
            }
            XCTFail("No order failed.")
        } catch {
            XCTAssertTrue("\(error)".contains("\n  Replay with seed: "), "\(error)")
        }
    }

    /// XCTest skips the test only if the error arrives as it was thrown.
    func testASkipInTheBodyArrivesUnchanged() async {
        do {
            try await withJobOrders { _ in throw XCTSkip("not today") }
            XCTFail("Nothing was thrown.")
        } catch {
            XCTAssertEqual((error as? XCTSkip)?.message, "not today", "\(error)")
        }
    }

    #if compiler(>=6.4) && canImport(Darwin)
    /// The failure that the next test provokes. `XCTExpectFailure` doesn't take
    /// one that comes from a thread of a run.
    override func record(_ issue: XCTIssue) {
        guard !issue.compactDescription.contains("still signed in") else { return }
        super.record(issue)
    }

    /// Swift Testing is told of a failing `XCTAssert` only by this XCTest.
    func testAFailingAssertionLeadsToTheSeed() async {
        do {
            try await withJobOrders { clock in
                assertSignedOut(await Self.nameAfterSigningOut(clock))
            }
            XCTFail("No order failed.")
        } catch {
            XCTAssertTrue("\(error)".contains("\n  An assertion failed at WithJobOrdersXCTests.swift:"), "\(error)")
            XCTAssertTrue("\(error)".contains("\n  Replay with seed: "), "\(error)")
        }
    }
    #endif
}
