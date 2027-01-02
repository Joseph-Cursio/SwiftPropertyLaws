/// Something that a scan read, with a name that other files may use.
package protocol ScannedDeclaration {
    var home: TypeHome { get }
    var accessLevel: AccessLevel { get }
}

package extension ScannedDeclaration {
    /// Whether other modules may use it.
    var isPublic: Bool { [.package, .public, .open].contains(accessLevel) }

    /// Whether only its own file sees it, or even less.
    var isHidden: Bool { accessLevel == .private || accessLevel == .fileprivate }
}
