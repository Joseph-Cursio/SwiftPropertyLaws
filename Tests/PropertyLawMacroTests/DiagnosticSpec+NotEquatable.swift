import SwiftSyntaxMacrosGenericTestSupport

extension DiagnosticSpec {
    /// The warning on a type with checks that need `Equatable`, which it
    /// doesn't declare.
    static func notEquatable(_ typeName: String, for protocolNames: String) -> Self {
        let isOne = !protocolNames.contains(",")
        return Self(
            message: "\(typeName) doesn't declare Equatable, which the \(isOne ? "check" : "checks") for "
                + "\(protocolNames) \(isOne ? "needs" : "need"). The test compiles only if an extension or a protocol "
                + "of your own adds it. To silence this, declare it here and nowhere else.",
            line: 1,
            column: 1,
            severity: .warning
        )
    }
}
