import AppleIntelligenceInference
import Foundation
import OSLog
import TimeTugKit

/// The slice of the engine that manages runtime providers (Shared 3.2.2). `Engine` is the real one; tests substitute a
/// recorder to check what is sent and in which order.
protocol RuntimeProviderControlling: AnyObject {
    func registerRuntimeProvider(provider: RuntimeProviderRegistration, callback: LocalDecisionProvider) throws
    func updateRuntimeModelAvailability(providerId: String, modelId: String, available: Bool) throws
    func selectRuntimeModel(providerId: String, modelId: String) throws
    func clearRuntimeSelection() throws
    func runtimeProviderSnapshot() throws -> RuntimeProviderSnapshot
}

extension Engine: RuntimeProviderControlling {}

/// Keeps Apple Local's three separate facts separate, on a running engine and without rebuilding it:
///
/// - **Registration**: made once per engine, as soon as this Mac can register the provider at all, whether or not the
///   model is usable yet. It never selects the provider.
/// - **Availability**: read live from the system and pushed to the engine only when it changed (`recheck`). It never
///   changes consent and never falls back to anything else.
/// - **Selection**: follows the user's own opt-in for the on-device duplicate finder (`setOptedIn`). Off, or never
///   turned on, the engine is rules-only and no calendar data reaches the provider.
@MainActor
final class AppleLocalRuntime {
    private static let log = Logger(subsystem: "com.timetug.app", category: "engine")

    private let runtime: AppleRuntimeProvider
    private var engine: (any RuntimeProviderControlling)?
    /// The availability last told to the engine; nil until it has been registered.
    private var pushedAvailability: Bool?
    private var selected = false
    private var optedIn = false

    /// Why the model can or cannot answer now, as of the last `attach` or `recheck`.
    private(set) var availability: LocalModelAvailability
    /// Called when `availability` changes, so the Settings text follows it.
    var onAvailabilityChange: ((LocalModelAvailability) -> Void)?

    init(runtime: AppleRuntimeProvider) {
        self.runtime = runtime
        availability = runtime.availability
    }

    /// Registers the provider on a new engine and applies the current opt-in. Call once per engine, before `start()`.
    /// The registration carries the availability as it is now, true or false.
    func attach(to engine: any RuntimeProviderControlling, optedIn: Bool) {
        self.engine = nil
        pushedAvailability = nil
        selected = false
        let registration = runtime.registration()
        do {
            try engine.registerRuntimeProvider(provider: registration, callback: runtime.provider)
        } catch {
            // The engine is rules-only without a provider; nothing else changes.
            Self.log.error("Apple Local was not registered: \(String(describing: error), privacy: .public)")
            return
        }
        self.engine = engine
        pushedAvailability = registration.models.first?.available
        setOptedIn(optedIn)
        recheck()  // pushes a change that happened since the registration was read
    }

    /// Reads the system's availability again and tells the engine if it changed. Safe to call as often as needed: it
    /// reads a local property, sends no event data, and does nothing when nothing changed.
    func recheck() {
        let now = runtime.availability
        publishAvailability(now)
        guard let engine else { return }
        if optedIn, !selected { select(on: engine) }  // a refused selection is retried, never dropped
        let available = now == .available
        guard available != pushedAvailability else { return }
        do {
            try engine.updateRuntimeModelAvailability(
                providerId: runtime.providerID, modelId: runtime.modelID, available: available)
            pushedAvailability = available
        } catch {
            // Not recorded as pushed, so the next recheck tries again.
            Self.log.error("Apple Local availability was not updated: \(String(describing: error), privacy: .public)")
        }
    }

    /// The user's opt-in. Turning it on selects Apple Local, turning it off clears the selection.
    func setOptedIn(_ enabled: Bool) {
        optedIn = enabled
        guard let engine, enabled != selected else { return }
        if enabled {
            select(on: engine)
            recheck()
        } else {
            do {
                try engine.clearRuntimeSelection()
                selected = false
            } catch {
                Self.log.error("Apple Local selection was not cleared: \(String(describing: error), privacy: .public)")
            }
        }
    }

    private func select(on engine: any RuntimeProviderControlling) {
        do {
            try engine.selectRuntimeModel(providerId: runtime.providerID, modelId: runtime.modelID)
            selected = true
        } catch {
            Self.log.error("Apple Local was not selected: \(String(describing: error), privacy: .public)")
        }
    }

    private func publishAvailability(_ now: LocalModelAvailability) {
        guard now != availability else { return }
        availability = now
        onAvailabilityChange?(now)
    }
}
