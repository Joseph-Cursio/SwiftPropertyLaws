/// The `func` that makes one self-referential type, and the name generated code
/// calls it by.
///
/// `GeneratorResolver` offers the text alone to other packages, as
/// `supportingDeclarations`. The discovery tool also needs the name, to write
/// the helpers its file calls and no others.
package struct RecursiveHelper: Sendable, Equatable {
    /// `__genFolder`, as `RecursiveGeneratorEmitter.helperName` spells it.
    package let name: String
    /// The whole `func`, with its doc comment.
    package let declaration: String

    package init(name: String, declaration: String) {
        self.name = name
        self.declaration = declaration
    }
}
