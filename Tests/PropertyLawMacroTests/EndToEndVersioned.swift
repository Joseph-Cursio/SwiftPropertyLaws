import PropertyBased // swiftlint:disable:this unused_import - used by the @PropertyLawSuite expansion
import PropertyLawKit // swiftlint:disable:this unused_import - used by the @PropertyLawSuite expansion
import PropertyLawMacro
import Testing // swiftlint:disable:this unused_import - used by the @PropertyLawSuite expansion

/// Holds only a `let` that already has a value, so there is nothing to pass and it is built with
/// no arguments.
@PropertyLawSuite
// swiftlint:disable:next unused_declaration - referenced only by the @PropertyLawSuite expansion
struct EndToEndConstantsOnly: Equatable, Sendable {
    // swiftlint:disable:next unused_declaration - the fixture's subject; the expansion reads it
    let version: Int = 1
}

/// Holds `let`s that already have a value, which the memberwise initializer does not take. The
/// expansion passed them, and declined a type with a `private` one. Compiling this file is the
/// proof that it no longer does either.
@PropertyLawSuite
// swiftlint:disable:next unused_declaration - referenced only by the @PropertyLawSuite expansion
struct EndToEndVersioned: Equatable, Sendable {
    // swiftlint:disable:next unused_declaration - the fixture's subject; the expansion reads it
    let version: Int = 1
    // swiftlint:disable:next unused_declaration - the fixture's subject; the expansion reads it
    private let note: String = "fixed"
    // swiftlint:disable:next unused_declaration - the fixture's subject; the expansion reads it
    let count: Int
    // swiftlint:disable:next unused_declaration - the fixture's subject; the expansion reads it
    var limit: Int = 4
}
