import Foundation
import TimeTugKit

/// What the engine needs to route duplicate decisions to Apple's on-device model: the registration (a snapshot) and the
/// provider. Hand both to `Engine.newWithLocalDecisionProvider`; register no `TextGenerator` alongside.
public struct AppleLocalDecisionSetup: Sendable {
    public let registration: LocalDecisionRegistration
    public let provider: any LocalDecisionProvider
    /// Why the registration is or is not available, for the status line (the engine only reports "no engine").
    public let availability: LocalModelAvailability

    public init(
        registration: LocalDecisionRegistration, provider: any LocalDecisionProvider,
        availability: LocalModelAvailability
    ) {
        self.registration = registration
        self.provider = provider
        self.availability = availability
    }
}

/// The one entry point the app calls. The engine owns the question, the evidence and the cache; this package only gives
/// it Apple's on-device model behind the typed `LocalDecisionProvider` seam.
public enum AppleIntelligence {
    public static let engine = EngineInfo(id: "apple-intelligence", displayName: "Apple Intelligence", isOnDevice: true)

    static let providerID = "apple-intelligence"
    /// **Constant, so an OS or model update does not invalidate cached typed verdicts.** The engine keys its verdict
    /// cache on the decision, its revision, and the exact `providerId` and `modelId` (verified in Shared 3.2.0,
    /// `same_appointment/worker.rs` `engine_id`); this value never changes, so a verdict recorded by one version of the
    /// system model is reused after the OS ships another, in either direction: a stale `same` keeps a merge the new
    /// model might not make (a wrong merge), and a stale `different` or `unsure` keeps a pair apart that the new model
    /// might merge (a missed merge). Apple documents no stable model or OS version identifier for `SystemLanguageModel`
    /// that this could be derived from, and none is invented here. Accepted risk, recorded in docs/architecture.md;
    /// revisit (bump this string) if a release is known to change the model's judgement.
    static let modelID = "apple-foundation-models-system"
    static let decisionID = "timetug.same_appointment.v1"

    /// The one generation slot of the whole process. Every provider this package makes uses it, so at most one
    /// generation is outstanding across engine reconstruction, even while an earlier engine's callback is stalled.
    static let sharedSlot = GenerationSlot()

    /// nil when this SDK or OS has no on-device Apple model API (the engine then runs rules-only, with no text model of
    /// any kind). A non-nil setup can still register as unavailable (Apple Intelligence off, unsupported hardware, model
    /// not ready): the engine then sends nothing.
    ///
    /// **Availability is a snapshot.** `registration.available` is read once, here, and the engine keeps it for its whole
    /// life. If Apple Intelligence is turned on or off, or the model finishes downloading, the engine must be shut down
    /// and rebuilt with a new setup. The provider rechecks the live state before and after each generation as well, but
    /// that can only withhold a vote, never make an unavailable registration route.
    ///
    /// `isEnabled` is the current opt-in, read before and after each generation.
    public static func makeLocalDecision(isEnabled: @escaping @Sendable () -> Bool) -> AppleLocalDecisionSetup? {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            return makeLocalDecision(model: AppleDecisionModel(), isEnabled: isEnabled)
        }
        #endif
        return nil
    }

    static func makeLocalDecision(
        model: any LocalDecisionModel, slot: GenerationSlot = sharedSlot, isEnabled: @escaping @Sendable () -> Bool
    ) -> AppleLocalDecisionSetup {
        AppleLocalDecisionSetup(
            registration: registration(available: model.isAvailable),
            provider: AppleLocalDecisionProvider(model: model, slot: slot, isEnabled: isEnabled),
            availability: model.availability)
    }

    static func registration(available: Bool) -> LocalDecisionRegistration {
        LocalDecisionRegistration(
            providerId: providerID, modelId: modelID, available: available, onDevice: true, supported: [decisionID])
    }
}
