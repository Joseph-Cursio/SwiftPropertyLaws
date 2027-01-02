@testable import PropertyLawMacroImpl
import SwiftSyntaxMacrosTestSupport
import Testing

/// What the macro makes of a property with a property wrapper, whose
/// declaration it can't see (issue #138).
struct WrappedPropertyTests {

    /// The macro can't look at the wrapper, which may hold a `Decimal`.
    @Test func aNumberUnderAWrapperFiresCannotDeriveWarning() {
        assertMacroExpansion(
            """
            @PropertyLawSuite
            struct Line: Equatable {
                @Money var price = 9.99
            }
            """,
            expandedSource: """
            struct Line: Equatable {
                @Money var price = 9.99
            }

            struct LinePropertyLawTests {
                @Test func equatable_Line() async throws {
                    try await checkEquatablePropertyLaws(
                        for: Line.self,
                        using: Line.gen()  // TODO: no generator derived — supply `static func gen()` \
            (this line will not compile)
                    )
                }
            }
            """,
            diagnostics: [
                DiagnosticSpec(
                    message: """
                        Cannot derive a generator for `Line`: property `price` is written \
                        without its type, and its initial value doesn't show which it is. \
                        Write the type, as in `var price: SomeType = ...`, or provide \
                        `static func gen() -> Generator<Line, some SendableSequenceType>`.
                        """,
                    line: 1, column: 1, severity: .warning
                ),
            ],
            macros: ["PropertyLawSuite": PropertyLawSuiteMacro.self]
        )
    }
}
