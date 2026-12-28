import PropertyBased // swiftlint:disable:this unused_import - used by the @PropertyLawSuite expansion
import PropertyLawKit // swiftlint:disable:this unused_import - used by the @PropertyLawSuite expansion
import PropertyLawMacro
import Testing // swiftlint:disable:this unused_import - used by the @PropertyLawSuite expansion

/// Two properties share one written type. The expansion passed only the last one, so compiling this
/// file is the proof that it now passes both.
@PropertyLawSuite
// swiftlint:disable:next unused_declaration - referenced only by the @PropertyLawSuite expansion
struct EndToEndSharedType: Equatable, Sendable {
    // swiftlint:disable:next unused_declaration - the fixture's subject; the expansion reads them
    let column, row: Int
    // swiftlint:disable:next unused_declaration - the fixture's subject; the expansion reads it
    var label: String
}
