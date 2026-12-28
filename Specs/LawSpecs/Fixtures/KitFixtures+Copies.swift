import Foundation
import PropertyLawKit

struct PlayQueue: ValueSemantic {
    final class Storage: @unchecked Sendable {
        var songs: [String]

        init(songs: [String] = []) {
            self.songs = songs
        }
    }

    enum Mutation: CaseIterable {
        case add
    }

    private var storage = Storage()

    static func == (left: Self, right: Self) -> Bool {
        left.storage.songs == right.storage.songs
    }

    static func makeProbe() -> Self {
        Self()
    }

    static func apply(_: Mutation, to queue: inout Self) {
        if !isKnownUniquelyReferenced(&queue.storage) {
            queue.storage = Storage(songs: queue.storage.songs)
        }
        queue.storage.songs.append("Intro")
    }
}

struct SketchPad: ValueSemantic {
    final class Storage: @unchecked Sendable {
        var strokes = 0
    }

    enum Mutation: CaseIterable {
        case draw
    }

    private let storage = Storage()

    static func == (left: Self, right: Self) -> Bool {
        left.storage.strokes == right.storage.strokes
    }

    static func makeProbe() -> Self {
        Self()
    }

    static func apply(_: Mutation, to pad: inout Self) {
        pad.storage.strokes += 1
    }
}

struct TicketMachine: ValueSemantic, @unchecked Sendable {
    enum Mutation: CaseIterable {
        case takeTicket
    }

    private let nextNumber: () -> Int
    private var lastTicket = 0

    init() {
        var number = 0
        nextNumber = {
            number += 1
            return number
        }
    }

    static func == (left: Self, right: Self) -> Bool {
        left.lastTicket == right.lastTicket
    }

    static func makeProbe() -> Self {
        Self()
    }

    static func apply(_: Mutation, to machine: inout Self) {
        machine.lastTicket = machine.nextNumber()
    }
}

struct LazyNotebook: ValueSemantic {
    final class Pages: @unchecked Sendable {
        var count = 0
    }

    enum Mutation: CaseIterable {
        case addPage
    }

    private var pages: Pages?

    static func == (left: Self, right: Self) -> Bool {
        left.pages?.count == right.pages?.count
    }

    static func makeProbe() -> Self {
        Self()
    }

    static func apply(_: Mutation, to notebook: inout Self) {
        let used = notebook.pages ?? Pages()
        used.count += 1
        notebook.pages = used
    }
}

struct SignedNote: ValueSemantic {
    enum Mutation: CaseIterable {
        case sign
    }

    private var signature: UUID?

    static func makeProbe() -> Self {
        Self()
    }

    static func apply(_: Mutation, to note: inout Self) {
        note.signature = UUID()
    }
}

// swiftlint:disable unused_declaration - only the synthesized == reads the id
struct NumberedReceipt: ValueSemantic {
    enum Mutation: CaseIterable {
        case addItem
    }

    let id = UUID()
    var items = 0

    static func makeProbe() -> Self {
        Self()
    }

    static func apply(_: Mutation, to receipt: inout Self) {
        receipt.items += 1
    }
}
// swiftlint:enable unused_declaration
final class CopiedPlaylist: DefensiveCopy, @unchecked Sendable {
    enum Mutation: CaseIterable {
        case add
    }

    private var songs: [String] = []

    static func == (left: CopiedPlaylist, right: CopiedPlaylist) -> Bool {
        left.songs == right.songs
    }

    static func makeProbe() -> CopiedPlaylist {
        CopiedPlaylist()
    }

    static func apply(_: Mutation, to playlist: CopiedPlaylist) {
        playlist.songs.append("Intro")
    }

    func copyUnderTest() -> CopiedPlaylist {
        let copy = CopiedPlaylist()
        copy.songs = songs
        return copy
    }
}

final class SamePlaylist: DefensiveCopy, @unchecked Sendable {
    enum Mutation: CaseIterable {
        case add
    }

    private var songs: [String] = []

    static func == (left: SamePlaylist, right: SamePlaylist) -> Bool {
        left.songs == right.songs
    }

    static func makeProbe() -> SamePlaylist {
        SamePlaylist()
    }

    static func apply(_: Mutation, to playlist: SamePlaylist) {
        playlist.songs.append("Intro")
    }

    func copyUnderTest() -> SamePlaylist {
        self
    }
}

final class ShallowPlaylist: DefensiveCopy, @unchecked Sendable {
    final class Songs {
        var titles: [String] = []
    }

    enum Mutation: CaseIterable {
        case add
    }

    private var songs = Songs()

    static func == (left: ShallowPlaylist, right: ShallowPlaylist) -> Bool {
        left.songs.titles == right.songs.titles
    }

    static func makeProbe() -> ShallowPlaylist {
        ShallowPlaylist()
    }

    static func apply(_: Mutation, to playlist: ShallowPlaylist) {
        playlist.songs.titles.append("Intro")
    }

    func copyUnderTest() -> ShallowPlaylist {
        let copy = ShallowPlaylist()
        copy.songs = songs
        return copy
    }
}

final class LazyPlaylist: DefensiveCopy, @unchecked Sendable {
    final class Songs {
        var titles: [String] = []
    }

    enum Mutation: CaseIterable {
        case add
    }

    private var songs: Songs?

    static func == (left: LazyPlaylist, right: LazyPlaylist) -> Bool {
        left.songs?.titles == right.songs?.titles
    }

    static func makeProbe() -> LazyPlaylist {
        LazyPlaylist()
    }

    static func apply(_: Mutation, to playlist: LazyPlaylist) {
        let used = playlist.songs ?? Songs()
        used.titles.append("Intro")
        playlist.songs = used
    }

    func copyUnderTest() -> LazyPlaylist {
        let copy = LazyPlaylist()
        copy.songs = songs
        return copy
    }
}

final class EmptiedPlaylist: DefensiveCopy, @unchecked Sendable {
    enum Mutation: CaseIterable {
        case add
    }

    private var songs: [String] = []

    static func == (left: EmptiedPlaylist, right: EmptiedPlaylist) -> Bool {
        left.songs == right.songs
    }

    static func makeProbe() -> EmptiedPlaylist {
        EmptiedPlaylist()
    }

    static func apply(_: Mutation, to playlist: EmptiedPlaylist) {
        playlist.songs.append("Intro")
    }

    func copyUnderTest() -> EmptiedPlaylist {
        EmptiedPlaylist()
    }
}

final class NumberedInvoice: DefensiveCopy, @unchecked Sendable {
    enum Mutation: CaseIterable {
        case addItem
    }

    private var id = UUID()
    private var items = 0

    static func == (left: NumberedInvoice, right: NumberedInvoice) -> Bool {
        left.id == right.id && left.items == right.items
    }

    static func makeProbe() -> NumberedInvoice {
        NumberedInvoice()
    }

    static func apply(_: Mutation, to invoice: NumberedInvoice) {
        invoice.items += 1
    }

    func copyUnderTest() -> NumberedInvoice {
        let copy = NumberedInvoice()
        copy.id = id
        copy.items = items
        return copy
    }
}

final class MemberByID: StableIdentity, @unchecked Sendable {
    enum Mutation: CaseIterable {
        case rename
    }

    let id = 7
    var name = "Ada"

    static func == (left: MemberByID, right: MemberByID) -> Bool {
        left.id == right.id
    }

    static func makeProbe() -> MemberByID {
        MemberByID()
    }

    static func apply(_: Mutation, to member: MemberByID) {
        member.name += "!"
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

final class MemberByName: StableIdentity, @unchecked Sendable {
    enum Mutation: CaseIterable {
        case rename
    }

    var name = "Ada"

    static func == (left: MemberByName, right: MemberByName) -> Bool {
        left.name == right.name
    }

    static func makeProbe() -> MemberByName {
        MemberByName()
    }

    static func apply(_: Mutation, to member: MemberByName) {
        member.name += "!"
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(name)
    }
}

final class SharedProbePlaylist: DefensiveCopy, @unchecked Sendable {
    final class Songs {
        var titles: [String] = []
    }

    enum Mutation: CaseIterable {
        case add
    }

    private static let sample = SharedProbePlaylist()

    private var songs = Songs()

    static func == (left: SharedProbePlaylist, right: SharedProbePlaylist) -> Bool {
        left.songs.titles == right.songs.titles
    }

    static func makeProbe() -> SharedProbePlaylist {
        sample
    }

    static func apply(_: Mutation, to playlist: SharedProbePlaylist) {
        playlist.songs.titles.append("Intro")
    }

    func copyUnderTest() -> SharedProbePlaylist {
        let copy = SharedProbePlaylist()
        copy.songs = songs
        return copy
    }
}

/// The types of the feature about copies and identity.
extension KitFixtures {
    static let forCopies = [
        "PlayQueue", "SketchPad", "TicketMachine", "LazyNotebook", "SignedNote", "NumberedReceipt", "CopiedPlaylist",
        "SamePlaylist", "ShallowPlaylist", "LazyPlaylist", "EmptiedPlaylist", "NumberedInvoice",
        "SharedProbePlaylist", "MemberByID", "MemberByName",
    ].map { KitFixture($0, checks: [:]) }
}
