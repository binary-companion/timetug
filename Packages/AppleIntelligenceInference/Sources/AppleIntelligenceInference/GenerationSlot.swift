import Foundation

/// The single generation slot. At most one model generation is outstanding per slot: `tryAcquire()` never waits, so a
/// caller that finds the slot occupied answers "no vote" at once instead of queueing behind a stalled generation. The
/// slot is freed only when its token is released, which the holder does when the underlying task has actually exited.
final class GenerationSlot: @unchecked Sendable {
    /// Proof of holding the slot. Releasing twice frees it once.
    final class Token: @unchecked Sendable {
        private let slot: GenerationSlot
        private var released = false

        fileprivate init(slot: GenerationSlot) { self.slot = slot }

        func release() {
            slot.lock.lock()
            defer { slot.lock.unlock() }
            guard !released else { return }
            released = true
            slot.occupied = false
        }
    }

    private let lock = NSLock()
    private var occupied = false

    func tryAcquire() -> Token? {
        lock.lock()
        defer { lock.unlock() }
        guard !occupied else { return nil }
        occupied = true
        return Token(slot: self)
    }
}
