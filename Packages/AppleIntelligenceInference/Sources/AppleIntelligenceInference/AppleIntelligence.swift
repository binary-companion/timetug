import Foundation
import TimeTugKit

/// Apple's on-device model as a runtime provider of the engine: the callback, plus the current registration. The
/// registration is built from the live availability each time it is asked for, so a supported Mac registers even while
/// Apple Intelligence is off or the model is still downloading, and a later recheck pushes the change to the running
/// engine (`updateRuntimeModelAvailability`) instead of rebuilding it. Registration, availability and the user's
/// selection are separate facts; nothing here selects the provider.
public final class AppleRuntimeProvider: Sendable {
    public let provider: any LocalDecisionProvider
    private let model: any LocalDecisionModel

    init(model: any LocalDecisionModel, provider: any LocalDecisionProvider) {
        self.model = model
        self.provider = provider
    }

    /// Why the model can or cannot answer right now. Read live on every call, never cached.
    public var availability: LocalModelAvailability { model.availability }

    public var providerID: String { AppleIntelligence.providerID }
    public var modelID: String { AppleIntelligence.modelID }

    /// The registration with the availability as it is now. It carries no calendar data.
    public func registration() -> RuntimeProviderRegistration {
        AppleIntelligence.registration(available: model.availability == .available)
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

    /// nil when this Mac cannot register the provider at all: the SDK or OS has no on-device Apple model API, or the
    /// hardware can never run it (`LocalModelAvailability.unsupported`). Then the engine is the plain one, rules-only,
    /// with no text model of any kind. A supported Mac always gets a provider, even when the model is not usable yet
    /// (Apple Intelligence off, still downloading): that is availability, which changes while the app runs.
    ///
    /// `isEnabled` is the current opt-in, read before and after each generation.
    public static func makeRuntimeProvider(isEnabled: @escaping @Sendable () -> Bool) -> AppleRuntimeProvider? {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            return makeRuntimeProvider(model: AppleDecisionModel(), isEnabled: isEnabled)
        }
        #endif
        return nil
    }

    static func makeRuntimeProvider(
        model: any LocalDecisionModel, slot: GenerationSlot = sharedSlot, isEnabled: @escaping @Sendable () -> Bool
    ) -> AppleRuntimeProvider? {
        guard model.availability != .unsupported else { return nil }
        return AppleRuntimeProvider(model: model, provider: AppleLocalDecisionProvider(model: model, slot: slot, isEnabled: isEnabled))
    }

    static func registration(available: Bool) -> RuntimeProviderRegistration {
        RuntimeProviderRegistration(
            providerId: providerID, revision: 0, onDevice: true,
            models: [RuntimeModelRegistration(modelId: modelID, available: available, supported: [decisionID])])
    }
}
