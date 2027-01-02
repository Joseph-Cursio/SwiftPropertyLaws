import Testing
import XCTest

// Helpers in a file of their own. A failure in one counts against the test that
// called it only if the run passes the test's task-local values on.

func expectSignedOut(_ name: String?, sourceLocation: SourceLocation = #_sourceLocation) {
    #expect(name == nil, "still signed in", sourceLocation: sourceLocation)
}

func assertSignedOut(_ name: String?, file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertNil(name, "still signed in", file: file, line: line)
}
