import Foundation
import Testing
import TimeTugKit
@testable import AppleIntelligenceInference
#if canImport(FoundationModels)
import FoundationModels
#endif

/// The real model is never called here: only the registration, the factory and the availability mapping are checked.
struct AppleIntelligenceFactoryTests {
    @Test func theEngineInfoIsTheOneTheAppHasAlwaysReported() {
        #expect(AppleIntelligence.engine.id == "apple-intelligence")
        #expect(AppleIntelligence.engine.displayName == "Apple Intelligence")
        #expect(AppleIntelligence.engine.isOnDevice)
    }

    @Test func theRegistrationDescribesAnOnDeviceModelForTheSameAppointmentDecision() {
        let registration = AppleIntelligence.registration(available: true)
        #expect(registration.providerId == "apple-intelligence")
        #expect(registration.revision == 0)
        #expect(registration.onDevice)
        let model = registration.models.first
        #expect(registration.models.count == 1)
        #expect(model?.modelId == "apple-foundation-models-system")
        #expect(model?.available == true)
        #expect(model?.supported == ["timetug.same_appointment.v1"])
        #expect(registration.providerId.utf8.count <= 128 && (model?.modelId.utf8.count ?? 0) <= 128)
    }

    @Test func aSupportedMacRegistersEvenWhileTheModelIsNotUsable() throws {
        let model = FakeDecisionModel(.answer("same"))
        model.isAvailable = false  // Apple Intelligence off, or still downloading
        let runtime = try #require(AppleIntelligence.makeRuntimeProvider(model: model, isEnabled: { true }))
        #expect(runtime.availability == .mayRecover)
        let registration = runtime.registration()
        #expect(registration.onDevice)
        #expect(registration.models.first?.available == false, "registered, but not available: never faked as available")
    }

    @Test func aMacThatCanNeverRunTheModelRegistersNothing() {
        let unsupported = FakeDecisionModel(.answer("same"))
        unsupported.isAvailable = false
        unsupported.unsupportedHere = true
        #expect(AppleIntelligence.makeRuntimeProvider(model: unsupported, isEnabled: { true }) == nil)
    }

    @Test func availabilityIsReadLiveEachTimeNotSnapshotted() throws {
        let model = FakeDecisionModel(.answer("same"))
        model.isAvailable = false
        let runtime = try #require(AppleIntelligence.makeRuntimeProvider(model: model, isEnabled: { true }))
        #expect(runtime.registration().models.first?.available == false)
        #expect(runtime.availability == .mayRecover)
        model.isAvailable = true
        #expect(runtime.registration().models.first?.available == true)
        #expect(runtime.availability == .available)
        model.isAvailable = false
        #expect(runtime.availability == .mayRecover)
    }

    @Test func providersMadeSeparatelyShareOneGenerationSlot() async {
        let stalled = FakeDecisionModel(.gated("same"))
        let first = try! #require(AppleIntelligence.makeRuntimeProvider(model: stalled, isEnabled: { true })).provider
        let second = try! #require(AppleIntelligence.makeRuntimeProvider(model: FakeDecisionModel(.answer("same")), isEnabled: { true })).provider
        let request = AppleLocalDecisionProviderTests.request(remainingMillis: 30_000)
        let task = Task { await first.decide(request: request) }
        #expect(await waitUntil { !stalled.calls.isEmpty })
        #expect(await second.decide(request: request) == nil, "one outstanding generation across engine reconstruction")
        task.cancel()
        _ = await task.value
        stalled.open()
        #expect(await waitUntil { stalled.exited == 1 })
        #expect(await waitUntil { if let t = AppleIntelligence.sharedSlot.tryAcquire() { t.release(); return true } else { return false } })
    }

    #if canImport(FoundationModels)
    @Test func availableMapsToAvailable() {
        guard #available(macOS 26.0, *) else { return }
        #expect(AppleDecisionModel.isAvailable(.available))
    }

    @Test func everyUnavailableReasonMapsToUnavailable() {
        guard #available(macOS 26.0, *) else { return }
        #expect(!AppleDecisionModel.isAvailable(.unavailable(.deviceNotEligible)))
        #expect(!AppleDecisionModel.isAvailable(.unavailable(.appleIntelligenceNotEnabled)))
        #expect(!AppleDecisionModel.isAvailable(.unavailable(.modelNotReady)))
    }

    @Test func theRuntimeSchemaIsBuiltFromTheOfferedIDsOnly() throws {
        guard #available(macOS 26.0, *) else { return }
        _ = try AppleDecisionModel.schema(choiceIDs: ["a", "b"])
        #expect(throws: (any Error).self) { try AppleDecisionModel.schema(choiceIDs: []) }
    }
    #endif
}
