import Foundation
import PropertyBased // swiftlint:disable:this unused_import - used by the @PropertyLawSuite expansion
import PropertyLawKit // swiftlint:disable:this unused_import - used by the @PropertyLawSuite expansion
import PropertyLawMacro
import Testing // swiftlint:disable:this unused_import - used by the @PropertyLawSuite expansion

// swiftlint:disable unused_declaration - the fixture's subjects; the expansions read them

@propertyWrapper
struct EndToEndWrapper: Equatable, Sendable {
    var wrappedValue: Int
}

/// Swift leaves the private wrapped property and the `lazy` one out of what the test can set.
@PropertyLawSuite
struct EndToEndUntypedLeftOut: Equatable, Sendable {
    @EndToEndWrapper private var hidden = 1
    lazy var total = makeTotal()
    var count = 0

    static func == (left: Self, right: Self) -> Bool { left.count == right.count }

    private func makeTotal() -> Int { count + hidden }
}

/// Every property is written without its type. The expansion used to pass over all of them and try the laws on
/// `EndToEndUntyped()` alone. Compiling this file is the proof that each has the type the value shows.
@PropertyLawSuite
struct EndToEndUntyped: Equatable, Sendable {
    let version = 1
    var retries = 3
    var ratio = -0.5
    var title = ""
    var isOn = false
    var limits = [1, 2.5]
    var names = [String]()
    var counts = ["a": 1]
    var id = UUID()
    var (low, high) = (0, 9)
}
// swiftlint:enable unused_declaration
