import Foundation
import Gherkin
import PropertyLawKit

/// A bounded space, whatever its cases are: how the kit names each of them, in order.
struct ShownSpace: Sendable {
    /// Such as `dates=0..<1 / extras=[]`.
    let addresses: [String]
    /// The value of each case, without the labels: `0..<1 / []`.
    let values: [String]

    init(_ space: Enumeration<some Sendable>) {
        addresses = space.indices.map(space.address(of:))
        values = space.indices.map { Self.text(of: space[$0]) }
    }

    /// The names of the cases, unless one of them names another value than the case holds: a check would then run on
    /// something else than its report says.
    func requireAddresses() throws -> [String] {
        for (address, value) in zip(addresses, values) {
            let named = address.components(separatedBy: " / ").map { part in
                part.components(separatedBy: "=").dropFirst().joined(separator: "=")
            }
            try expect(named.joined(separator: " / ") == value, "The case called \(address) holds \(value).")
        }
        return addresses
    }

    /// A value as a case's name shows it. A pair is shown as its two parts.
    static func text(of value: some Any) -> String {
        let mirror = Mirror(reflecting: value)
        guard mirror.displayStyle == .tuple else {
            return "\(value)"
        }
        return mirror.children.map { text(of: $0.value) }.joined(separator: " / ")
    }
}

extension ShownCode where Body == @Sendable () -> ShownSpace {
    init(
        file: String = #filePath,
        line: Int = #line,
        _ space: @escaping @Sendable () -> Enumeration<some Sendable>
    ) {
        self.init({ ShownSpace(space()) }, file: file, line: line)
    }
}

extension ShownCode where Body == @Sendable () async throws -> [CheckResult] {
    init(
        file: String = #filePath,
        line: Int = #line,
        _ check: @escaping @Sendable () async throws -> [CheckResult]
    ) {
        self.init(check, file: file, line: line)
    }
}
