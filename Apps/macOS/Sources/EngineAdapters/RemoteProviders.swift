import Foundation
import TimeTugKit

/// The external AI services the user can opt into (ADR 0024). The engine's portable adapters speak each protocol; the
/// Mac supplies the address, the model name, the key and the HTTPS exchange.
enum RemoteProviderKind: String, CaseIterable, Identifiable {
    case openAI = "openai", anthropic, jev

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .openAI: "OpenAI"
        case .anthropic: "Anthropic"
        case .jev: "TypeSafe (Jev)"
        }
    }

    var endpoint: String {
        switch self {
        case .openAI: "https://api.openai.com/v1/responses"
        case .anthropic: "https://api.anthropic.com/v1/messages"
        case .jev: "https://api.typesafe.ai/v1/systemone"
        }
    }

    /// A small, inexpensive model; the user can type another.
    var defaultModel: String {
        switch self {
        case .openAI: "gpt-6-luna"
        case .anthropic: "claude-haiku-5-5"
        case .jev: "jev-latest"
        }
    }

    var wireProtocol: RemoteProtocol {
        switch self {
        case .openAI: .openAi
        case .anthropic: .anthropic
        case .jev: .jev
        }
    }

    func authorizationHeader(key: String) -> (name: String, value: String) {
        switch self {
        case .openAI, .jev: ("Authorization", "Bearer \(key)")
        case .anthropic: ("x-api-key", key)
        }
    }
}

/// What the user chose. No secret is kept here: keys are in `RemoteKeyStore`.
struct RemoteInferencePreferences {
    let defaults: UserDefaults

    private static let choiceKey = "remoteInference.provider.v1"
    private static func consentKey(_ kind: RemoteProviderKind) -> String { "remoteInference.consent.\(kind.rawValue).v1" }
    private static func modelKey(_ kind: RemoteProviderKind) -> String { "remoteInference.model.\(kind.rawValue).v1" }

    /// nil means the duplicate finder on this Mac, the default.
    var choice: RemoteProviderKind? {
        get { defaults.string(forKey: Self.choiceKey).flatMap(RemoteProviderKind.init(rawValue:)) }
        nonmutating set { defaults.set(newValue?.rawValue, forKey: Self.choiceKey) }
    }

    /// Off until the user turns it on, separately for each provider.
    func isConsented(_ kind: RemoteProviderKind) -> Bool { defaults.bool(forKey: Self.consentKey(kind)) }
    func setConsent(_ granted: Bool, for kind: RemoteProviderKind) { defaults.set(granted, forKey: Self.consentKey(kind)) }

    func model(for kind: RemoteProviderKind) -> String {
        let stored = defaults.string(forKey: Self.modelKey(kind))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return stored.isEmpty ? kind.defaultModel : stored
    }

    func setModel(_ model: String, for kind: RemoteProviderKind) { defaults.set(model, forKey: Self.modelKey(kind)) }
}

/// API keys, in the app's credential store (the Keychain) under ids no calendar account can have.
struct RemoteKeyStore: Sendable {
    let credentials: any CredentialStore

    private func id(_ kind: RemoteProviderKind) -> String { "inference:\(kind.rawValue)" }

    func key(for kind: RemoteProviderKind) async -> String? {
        let key = try? await credentials.secrets(connectionId: id(kind))?["apiKey"]
        return key?.isEmpty == false ? key : nil
    }

    func set(_ key: String, for kind: RemoteProviderKind) async throws {
        try await credentials.setSecrets(secrets: ["apiKey": key], connectionId: id(kind))
    }

    func remove(for kind: RemoteProviderKind) async throws {
        try await credentials.removeSecrets(connectionId: id(kind))
    }
}
