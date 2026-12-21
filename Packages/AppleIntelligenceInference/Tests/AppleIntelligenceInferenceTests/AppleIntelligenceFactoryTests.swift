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
        #expect(registration.modelId == "apple-foundation-models-system")
        #expect(registration.available)
        #expect(registration.onDevice)
        #expect(registration.supported == ["timetug.same_appointment.v1"])
        #expect(registration.providerId.utf8.count <= 128 && registration.modelId.utf8.count <= 128)
    }

    @Test func anUnavailableModelIsRegisteredAsUnavailableNotOmitted() {
        let model = FakeDecisionModel(.answer("same"))
        model.isAvailable = false
        let setup = AppleIntelligence.makeLocalDecision(model: model, isEnabled: { true })
        #expect(!setup.registration.available)
        #expect(setup.registration.onDevice)
    }

    @Test func theSetupSaysWhetherAnUnavailableModelCouldRecoverOrCannotRunHere() {
        let ready = FakeDecisionModel(.answer("same"))
        #expect(AppleIntelligence.makeLocalDecision(model: ready, isEnabled: { true }).availability == .available)
        let notReady = FakeDecisionModel(.answer("same"))
        notReady.isAvailable = false
        #expect(AppleIntelligence.makeLocalDecision(model: notReady, isEnabled: { true }).availability == .mayRecover)
        let unsupported = FakeDecisionModel(.answer("same"))
        unsupported.isAvailable = false
        unsupported.unsupportedHere = true
        let setup = AppleIntelligence.makeLocalDecision(model: unsupported, isEnabled: { true })
        #expect(setup.availability == .unsupported)
        #expect(!setup.registration.available)
    }

    @Test func availabilityIsASnapshotTakenWhenTheSetupIsMade() {
        let model = FakeDecisionModel(.answer("same"))
        let setup = AppleIntelligence.makeLocalDecision(model: model, isEnabled: { true })
        #expect(setup.registration.available)
        model.isAvailable = false
        #expect(setup.registration.available, "a registration never changes; the app rebuilds the engine for a new one")
    }

    @Test func providersMadeSeparatelyShareOneGenerationSlot() async {
        let stalled = FakeDecisionModel(.gated("same"))
        let first = AppleIntelligence.makeLocalDecision(model: stalled, isEnabled: { true }).provider
        let second = AppleIntelligence.makeLocalDecision(model: FakeDecisionModel(.answer("same")), isEnabled: { true }).provider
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
