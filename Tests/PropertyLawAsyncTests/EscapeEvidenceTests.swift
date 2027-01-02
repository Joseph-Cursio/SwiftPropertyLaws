@testable import PropertyLawAsync
import Testing

/// Which signs count, and that none does once teardown has run a job.
struct EscapeEvidenceTests {
    @Test func theFirstSignIsKept() {
        let evidence = EscapeEvidence()
        evidence.record(.clockUsedFromOutside)
        evidence.record(.bodyFinishedOutside)
        evidence.excuseTheRest()
        #expect(evidence.kind == .clockUsedFromOutside)
    }

    @Test func noSignCountsOnceTeardownHasRunAJob() {
        let evidence = EscapeEvidence()
        evidence.excuseTheRest()
        evidence.record(.taskResumedFromOutside)
        #expect(evidence.kind == nil)
    }
}
