@testable import PropertyLawSyntaxSupport
import SwiftParser
import SwiftSyntax
import Testing

/// Which extensions leave a generic parameter open, as far as their own text shows (issue #123).
struct OpenTypeTests {

    /// A bare `Task` may well be the module's own type, and `Shop.Array` is Shop's.
    @Test(arguments: [
        ("extension Array {}", "Array"), ("extension Swift.Array {}", "Array"), ("extension Swift.Result {}", "Result"),
        ("extension _Concurrency.Task {}", "Task"), ("extension Task where Success: Equatable {}", "Task"),
        ("extension Task {}", nil), ("extension Result {}", nil), ("extension Measurement {}", nil),
        ("extension Predicate {}", nil), ("extension Shop.Array {}", nil), ("extension Shop.Lists.Array {}", nil),
        ("extension Array where Element == Int {}", nil),
    ] as [(String, String?)])
    func extensions(source: String, open: String?) throws {
        let declaration = try #require(Parser.parse(source: source).statements.first?.item)
        #expect(GenericParameters.openType(around: Syntax(declaration)) == open)
    }
}
