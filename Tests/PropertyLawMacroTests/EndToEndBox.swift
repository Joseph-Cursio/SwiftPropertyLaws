import PropertyBased // swiftlint:disable:this unused_import - used by the @PropertyLawSuite expansion
import PropertyLawKit // swiftlint:disable:this unused_import - used by the @PropertyLawSuite expansion
import PropertyLawMacro
import Testing // swiftlint:disable:this unused_import - used by the @PropertyLawSuite expansion

/// Generic types whose parameters are fixed, which therefore keep their tests. Compiling this file
/// is the proof that the tests can name them (issue #123).

/// Its `gen()` says what the parameter is.
@PropertyLawSuite
struct EndToEndBox<Item>: Equatable, Sendable {
    let size: Int

    // swiftlint:disable:next unused_declaration - called only by the @PropertyLawSuite expansion
    static func gen() -> Generator<Self, some SendableSequenceType> where Item == Int {
        Gen<Int>.int().map { Self(size: $0) }
    }
}

extension EndToEndBox where Item == Int {
    @PropertyLawSuite
    // swiftlint:disable:next unused_declaration - referenced only by the @PropertyLawSuite expansion
    struct Label: Equatable, Sendable {
        // swiftlint:disable:next unused_declaration - the fixture's subject; the expansion reads it
        let text: String
    }
}

extension EndToEndBox<String> {
    @PropertyLawSuite
    // swiftlint:disable:next unused_declaration - referenced only by the @PropertyLawSuite expansion
    struct Ribbon: Equatable, Sendable {
        // swiftlint:disable:next unused_declaration - the fixture's subject; the expansion reads it
        let length: Int
    }
}
