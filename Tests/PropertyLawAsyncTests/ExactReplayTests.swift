import Foundation
import PropertyLawAsync
import PropertyLawKit
import Testing

/// One seed is one order, whatever memory the process hands out meanwhile.
struct ExactReplayTests {
    /// What the tasks did, in order, and memory that is taken and not given back.
    private final class Notes: @unchecked Sendable {
        private let lock = NSLock()
        private var entries: [String] = []
        private var blocks: [UnsafeMutableRawPointer] = []

        var all: [String] {
            lock.lock()
            defer { lock.unlock() }
            return entries
        }

        deinit {
            for block in blocks {
                block.deallocate()
            }
        }

        func add(_ entry: String) {
            lock.lock()
            entries.append(entry)
            lock.unlock()
        }

        /// Takes blocks of the sizes that a job may have, so the address of a job
        /// that was just freed is not used for the next one.
        func takeMemory() {
            lock.lock()
            for size in stride(from: 16, through: 512, by: 16) {
                for _ in 0 ..< 4 {
                    blocks.append(.allocate(byteCount: size, alignment: 16))
                }
            }
            lock.unlock()
        }
    }

    private actor Shared {
        private let notes: Notes
        private let takesMemory: Bool

        init(_ notes: Notes, takesMemory: Bool) {
            self.notes = notes
            self.takesMemory = takesMemory
        }

        func work(_ name: String) async {
            if takesMemory { notes.takeMemory() }
            notes.add(name)
            await hopToTheGenericExecutor()
            if takesMemory { notes.takeMemory() }
            notes.add(name.uppercased())
        }
    }

    private func order(ofSeed seed: UInt64, _ threading: ThreadingModel, takesMemory: Bool) async throws -> [String] {
        let notes = Notes()
        try await withJobOrders(replaying: seed, threading: threading) { _ in
            let shared = Shared(notes, takesMemory: takesMemory)
            await withTaskGroup(of: Void.self) { group in
                for name in ["a", "b", "c"] {
                    group.addTask {
                        for _ in 0 ..< 3 { await shared.work(name) }
                    }
                }
            }
        }
        return notes.all
    }

    @Test(arguments: [ThreadingModel.splitAtHops, .singleThreaded])
    func aSeedIsOneOrderWhateverTheMemoryIsUsedFor(_ threading: ThreadingModel) async throws {
        for seed in UInt64(1) ... 200 {
            let expected = try await order(ofSeed: seed, threading, takesMemory: false)
            #expect(try await order(ofSeed: seed, threading, takesMemory: true) == expected, "seed \(seed)")
        }
    }
}
