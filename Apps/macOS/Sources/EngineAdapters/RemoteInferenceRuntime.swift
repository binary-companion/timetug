import Foundation
import OSLog
import TimeTugKit

/// The slice of the engine that manages remote providers.
protocol RemoteProviderControlling: AnyObject {
    func registerRemoteProvider(provider: RemoteProviderRegistration, transport: RemoteTransport) throws
    func setRemoteProviderConsent(providerId: String, granted: Bool) throws
    func testRemoteProvider(providerId: String) async throws -> RemoteTestOutcome
    func removeRuntimeProvider(providerId: String) throws -> RuntimeProviderChange
    func selectRuntimeModel(providerId: String, modelId: String) throws
    func clearRuntimeSelection() throws
}

extension Engine: RemoteProviderControlling {}

/// The one place that decides which duplicate finder the engine uses: the chosen service, or else Apple's model on this
/// Mac. A chosen service that is not consented leaves the engine rules-only; it never falls back to the other.
enum InferenceSelection {
    @MainActor
    static func apply(enabled: Bool, apple: AppleLocalRuntime?, remote: RemoteInferenceRuntime?) {
        let remoteChosen = remote?.preferences.choice != nil
        // Whichever is being left goes first, so the two never clear each other's selection.
        if remoteChosen {
            apple?.setOptedIn(false)
            remote?.apply(inferenceEnabled: enabled)
        } else {
            remote?.apply(inferenceEnabled: enabled)
            apple?.setOptedIn(enabled)
        }
    }
}

/// What the connection test found, as the user needs to hear it.
enum RemoteTestResult: Equatable {
    case succeeded, notConsented, noKey, badKey, rateLimited, dailyLimit, offline, timedOut, badReply, providerError
}

extension RemoteSendIssue {
    /// The connection-test result for a failed send.
    var testResult: RemoteTestResult {
        switch self {
        case .noKey: .noKey
        case .badKey: .badKey
        case .rateLimited: .rateLimited
        case .dailyLimit: .dailyLimit
        case .offline: .offline
        case .timedOut: .timedOut
        case .serverError: .providerError
        }
    }
}

/// Keeps the engine in step with the user's choice of external AI service:
///
/// - a provider is **registered and consented** only while the user's consent for that provider is on; withdrawing it,
///   or choosing another provider, removes it at once, which cancels what was in flight;
/// - it is **selected** only while the duplicate finder itself is on. Otherwise nothing is sent but the made-up events
///   of a connection test the user asks for.
@MainActor
final class RemoteInferenceRuntime {
    private static let log = Logger(subsystem: "com.timetug.app", category: "engine")

    private struct Registered: Equatable {
        let kind: RemoteProviderKind
        let model: String
    }

    let preferences: RemoteInferencePreferences
    let keys: RemoteKeyStore
    /// One for the app: a change of provider, model or consent must not reset the ceilings.
    private let limiter: RemoteUsageLimiter
    private let http: RemoteHTTP
    private var engine: (any RemoteProviderControlling)?
    private var registered: Registered?
    private var transport: RemoteInferenceTransport?
    private var selected = false

    init(preferences: RemoteInferencePreferences, keys: RemoteKeyStore, limiter: RemoteUsageLimiter,
         http: @escaping RemoteHTTP = RemoteInferenceTransport.urlSession) {
        self.preferences = preferences
        self.keys = keys
        self.limiter = limiter
        self.http = http
    }

    func attach(to engine: any RemoteProviderControlling, inferenceEnabled: Bool) {
        self.engine = engine
        registered = nil
        transport = nil
        selected = false
        apply(inferenceEnabled: inferenceEnabled)
    }

    /// Call after any change to the choice, a consent, a model name or the duplicate finder's switch.
    func apply(inferenceEnabled: Bool) {
        guard let engine else { return }
        let wanted = preferences.choice.flatMap { kind in
            preferences.isConsented(kind) ? Registered(kind: kind, model: preferences.model(for: kind)) : nil
        }
        do {
            if registered != wanted {
                if let old = registered {
                    registered = nil
                    transport = nil
                    selected = false
                    // Consent goes first: that alone stops anything being sent, whatever the removal does.
                    try? engine.setRemoteProviderConsent(providerId: old.kind.rawValue, granted: false)
                    _ = try? engine.removeRuntimeProvider(providerId: old.kind.rawValue)
                }
                if let wanted {
                    let transport = RemoteInferenceTransport(kind: wanted.kind, keys: keys, limiter: limiter, http: http)
                    try engine.registerRemoteProvider(
                        provider: RemoteProviderRegistration(
                            providerId: wanted.kind.rawValue, revision: 0, protocol: wanted.kind.wireProtocol,
                            endpoint: wanted.kind.endpoint, modelId: wanted.model),
                        transport: transport)
                    registered = wanted
                    self.transport = transport
                    try engine.setRemoteProviderConsent(providerId: wanted.kind.rawValue, granted: true)
                }
            }
            if inferenceEnabled, let registered, !selected {
                try engine.selectRuntimeModel(providerId: registered.kind.rawValue, modelId: registered.model)
                selected = true
            } else if !inferenceEnabled, selected {
                try engine.clearRuntimeSelection()
                selected = false
            }
        } catch {
            // The engine stays rules-only for what it refused.
            Self.log.error("The external provider was not applied: \(String(describing: error), privacy: .public)")
        }
    }

    /// Sends made-up events, never calendar data, to the consented provider.
    func testConnection() async -> RemoteTestResult {
        guard let engine, let registered, let transport else { return .notConsented }
        guard await keys.key(for: registered.kind) != nil else { return .noKey }
        guard let outcome = try? await engine.testRemoteProvider(providerId: registered.kind.rawValue) else {
            return .notConsented
        }
        if outcome == .succeeded { return .succeeded }
        if let issue = transport.lastIssue { return issue.testResult }
        switch outcome {
        case .badReply: return .badReply
        case .timedOut: return .timedOut
        case .unreachable: return .offline
        default: return .providerError
        }
    }
}
