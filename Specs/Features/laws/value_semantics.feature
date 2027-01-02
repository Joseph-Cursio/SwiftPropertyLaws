Feature: Checking that copies are independent and identities are stable
  A struct that holds a class can share it with its copies. A class's `copy()` can do the same. An object whose hash
  changes gets lost in a `Set`. A type that conforms to `ValueSemantic`, `DefensiveCopy` or `StableIdentity` promises that
  this can't happen. It lists the ways it can change, and the check applies them in random order.

  Rule: Changing a copy of a value leaves the original as it was

    Scenario: A struct that copies its storage before changing it
      Given the type:
        """swift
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
        """
      When the ValueSemantic laws are checked on random sequences of 1 to 8 changes
      Then every law holds:
        | law                                                    |
        | ValueSemantic.copyMutationDoesNotLeak                  |
        | ValueSemantic.copyMutationDoesNotLeakUnderInterleaving |

    # Each sequence tried has four changes or more. The report is cut down to the one that is enough.
    Scenario: A struct that changes the storage it shares with its copy
      Given the type:
        """swift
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
        """
      When the ValueSemantic laws are checked on random sequences of 4 to 8 changes
      Then the check throws, naming these laws:
        | law                                                    | tier   |
        | ValueSemantic.copyMutationDoesNotLeak                  | Strict |
        | ValueSemantic.copyMutationDoesNotLeakUnderInterleaving | Strict |
      And the counterexample to "ValueSemantic.copyMutationDoesNotLeak" mentions "applying [draw] to the copy alone"

    Scenario: A shared counter that shows only when the original changes next
      Given the type:
        """swift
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
        """
      When the ValueSemantic laws are checked on random sequences of 4 to 8 changes
      Then the check throws, naming these laws:
        | law                                                    | tier   |
        | ValueSemantic.copyMutationDoesNotLeakUnderInterleaving | Strict |
      And the counterexample to "ValueSemantic.copyMutationDoesNotLeakUnderInterleaving" mentions "applying [takeTicket] to a copy, then [takeTicket] to the original"

    # A new notebook has no pages to share. A copy made after the first page shares them all, so the check copies both a
    # new value and one that has been changed.
    Scenario: A struct that makes its storage when it first needs it
      Given the type:
        """swift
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
        """
      When the ValueSemantic laws are checked on random sequences of 1 to 8 changes
      Then the check throws, naming these laws:
        | law                                                    | tier   |
        | ValueSemantic.copyMutationDoesNotLeak                  | Strict |
        | ValueSemantic.copyMutationDoesNotLeakUnderInterleaving | Strict |
      And the counterexample to "ValueSemantic.copyMutationDoesNotLeak" mentions "applying [addPage] to a probe, copying it"

    # Two notes signed the same way get different identifiers, so they aren't equal. That isn't the copy's doing.
    Scenario: A struct that gets a new identifier when it changes
      Given the type:
        """swift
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
        """
      When the ValueSemantic laws are checked on random sequences of 1 to 8 changes
      Then every law holds:
        | law                                                    |
        | ValueSemantic.copyMutationDoesNotLeak                  |
        | ValueSemantic.copyMutationDoesNotLeakUnderInterleaving |

  Rule: A copy method returns another object, which shares nothing that can change

    Scenario: The songs are copied
      Given the type:
        """swift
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
        """
      When the DefensiveCopy laws are checked on random sequences of 1 to 8 changes
      Then every law holds:
        | law                                  |
        | DefensiveCopy.copyIsDistinctInstance |
        | DefensiveCopy.copyIsIndependent      |
        | DefensiveCopy.copyEqualsSource       |

    Scenario: The copy is the object itself
      Given the type:
        """swift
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
        """
      When the DefensiveCopy laws are checked on random sequences of 1 to 8 changes
      Then the check throws, naming these laws:
        | law                                  | tier   |
        | DefensiveCopy.copyIsDistinctInstance | Strict |
        | DefensiveCopy.copyIsIndependent      | Strict |

    Scenario: The copy is another object with the same list of songs inside
      Given the type:
        """swift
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
        """
      When the DefensiveCopy laws are checked on random sequences of 4 to 8 changes
      Then the check throws, naming these laws:
        | law                             | tier   |
        | DefensiveCopy.copyIsIndependent | Strict |
      And the counterexample to "DefensiveCopy.copyIsIndependent" mentions "applying [add] to the copy alone"

    Scenario: The copy shares a list of songs that the first change makes
      Given the type:
        """swift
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
        """
      When the DefensiveCopy laws are checked on random sequences of 4 to 8 changes
      Then the check throws, naming these laws:
        | law                             | tier   |
        | DefensiveCopy.copyIsIndependent | Strict |
      And the counterexample to "DefensiveCopy.copyIsIndependent" mentions "applying [add] to a probe, copying it"

    Scenario: The copy is empty
      Given the type:
        """swift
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
        """
      When the DefensiveCopy laws are checked on random sequences of 1 to 8 changes
      Then the check throws, naming these laws:
        | law                            | tier   |
        | DefensiveCopy.copyEqualsSource | Strict |
      And the counterexample to "DefensiveCopy.copyEqualsSource" mentions "after applying [add] to a probe, its copy isn't equal to it"

  Rule: `makeProbe()` returns an equal but separate value each time

    # Every receipt gets an identifier of its own, so no two are equal. Nothing is shared.
    Scenario: Both laws say when two of them aren't equal
      Given the type:
        """swift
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
        """
      When the ValueSemantic laws are checked on random sequences of 0 to 8 changes
      Then the counterexample to "ValueSemantic.copyMutationDoesNotLeak" mentions "two independently-built probes are not equal before any mutation"
      And the counterexample to "ValueSemantic.copyMutationDoesNotLeakUnderInterleaving" mentions "two independently-built probes are not equal before any mutation"

    Scenario: The check of a copy method says so too
      Given the type:
        """swift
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
        """
      When the DefensiveCopy laws are checked on random sequences of 0 to 8 changes
      Then the check throws, naming these laws:
        | law                             | tier   |
        | DefensiveCopy.copyIsIndependent | Strict |
      And the counterexample to "DefensiveCopy.copyIsIndependent" mentions "two independently-built probes are not equal before any mutation"

    # The songs are shared here too, but the original and the object it is compared with are one and the same, so they
    # are always equal. The documentation asks for separate ones. Should the check make sure?
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/201
    @undecided
    Scenario: The same object each time hides a copy that shares its songs
      Given the type:
        """swift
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
        """
      When the DefensiveCopy laws are checked on random sequences of 1 to 8 changes
      Then every law holds:
        | law                                  |
        | DefensiveCopy.copyIsDistinctInstance |
        | DefensiveCopy.copyIsIndependent      |
        | DefensiveCopy.copyEqualsSource       |

  Rule: Changing an object leaves its hash, and what it equals, as they were

    Scenario: Members are told apart by a number that never changes
      Given the type:
        """swift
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
        """
      When the StableIdentity laws are checked on random sequences of 1 to 8 changes
      Then every law holds:
        | law                                        |
        | StableIdentity.hashStableUnderMutation     |
        | StableIdentity.equalityStableUnderMutation |

    Scenario: Members are told apart by a name they can change
      Given the type:
        """swift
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
        """
      When the StableIdentity laws are checked on random sequences of 4 to 8 changes
      Then the check throws, naming these laws:
        | law                                        | tier   |
        | StableIdentity.hashStableUnderMutation     | Strict |
        | StableIdentity.equalityStableUnderMutation | Strict |
      And the counterexample to "StableIdentity.hashStableUnderMutation" mentions "changed after mutation [rename]"

  # A macro sees only the declaration it is attached to. The members are left out here: it doesn't look at them.
  Rule: Each protocol has a macro that writes its test

    Scenario Outline: @<macro> checks the <check> laws
      When @<macro> is attached to:
        """swift
        <declaration> {}
        """
      Then the macro writes these law checks:
        | type   | check   |
        | <type> | <check> |

      Examples:
        | macro               | declaration                                              | type      | check          |
        | ValueSemanticTests  | struct SketchPad: ValueSemantic                          | SketchPad | ValueSemantic  |
        | DefensiveCopyTests  | final class Playlist: DefensiveCopy, @unchecked Sendable | Playlist  | DefensiveCopy  |
        | StableIdentityTests | final class Member: StableIdentity, @unchecked Sendable  | Member    | StableIdentity |

    # Every check needs a Sendable type, and Swift doesn't work that out for a class. The macro writes the test all the
    # same, because an extension it can't see may say it.
    Scenario: A class that doesn't say it is Sendable gets a warning
      When @DefensiveCopyTests is attached to:
        """swift
        final class Playlist: DefensiveCopy {}
        """
      Then the macro warns "Playlist is a class that doesn't declare Sendable", and writes these law checks:
        | type     | check         |
        | Playlist | DefensiveCopy |

    Scenario: In Swift 5 mode that test compiles, so there is no warning
      When @DefensiveCopyTests is attached in Swift 5 mode to:
        """swift
        final class Playlist: DefensiveCopy {}
        """
      Then the macro writes these law checks:
        | type     | check         |
        | Playlist | DefensiveCopy |

    Scenario: On something that isn't a type, the error names the macro
      When @ValueSemanticTests is attached to:
        """swift
        func draw() {}
        """
      Then the macro writes nothing, and says "@ValueSemanticTests must decorate a struct, class, enum, or actor."
