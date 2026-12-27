import PropertyLawCore

/// Writes the functions that make self-referential types into a generated file.
///
/// The generator for `struct Folder { let subfolders: [Folder] }` calls
/// `__genFolder`, because an expression can't contain itself. The file has to
/// declare that function, or nothing in its test target compiles.
enum RecursiveHelperWriter {

    /// The helpers that `code` calls, and the ones those call, each after a
    /// blank line. Empty when it calls none.
    ///
    /// **Only the ones it calls.** The scan resolves every type it might need,
    /// also for a test that is suppressed or a type that gets no generator, and
    /// a helper left over from those can name a type the file can't use.
    ///
    /// **`private`**, because two generated files can share a test target: a
    /// scaffold moved next to the tests, or the files of two targets. Both may
    /// need the same helper.
    static func lines(calledIn code: [String], from helpers: [RecursiveHelper]) -> [String] {
        var called: [RecursiveHelper] = []
        var unread = code
        while let text = unread.popLast() {
            for helper in helpers where !called.contains(helper) && text.contains("\(helper.name)(") {
                called.append(helper)
                unread.append(helper.declaration)
            }
        }
        // In the resolver's order, which is by type name, so that running the
        // tool again gives the same file.
        return helpers.filter(called.contains).flatMap { helper in
            ["", privateDeclaration(of: helper)]
        }
    }

    /// The declaration starts with a doc comment, so `private` goes before its
    /// `func`.
    private static func privateDeclaration(of helper: RecursiveHelper) -> String {
        helper.declaration.replacing("func \(helper.name)(", with: "private func \(helper.name)(")
    }
}
