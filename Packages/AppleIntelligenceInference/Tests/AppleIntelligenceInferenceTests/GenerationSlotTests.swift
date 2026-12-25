import Foundation
import Testing
@testable import AppleIntelligenceInference

/// The one-generation-at-a-time rule: a slot is taken without waiting, and only the release of its token frees it.
struct GenerationSlotTests {
    @Test func aFreeSlotIsTaken() {
        let slot = GenerationSlot()
        #expect(slot.tryAcquire() != nil)
    }

    @Test func anOccupiedSlotRefusesAtOnceInsteadOfQueueing() {
        let slot = GenerationSlot()
        let held = slot.tryAcquire()
        #expect(held != nil)
        #expect(slot.tryAcquire() == nil)
    }

    @Test func releasingTheTokenFreesTheSlotOnce() {
        let slot = GenerationSlot()
        let token = slot.tryAcquire()
        token?.release()
        token?.release()  // a second release must not free a slot someone else now holds
        let next = slot.tryAcquire()
        #expect(next != nil)
        #expect(slot.tryAcquire() == nil)
    }
}
