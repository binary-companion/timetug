import Foundation
import TimeTugKit

/// The Settings state of the external AI services. Every change is applied at once through `onChange`.
@MainActor
final class RemoteInferenceModel: ObservableObject {
    @Published private(set) var choice: RemoteProviderKind?
    @Published private(set) var consented = false
    @Published private(set) var modelName = ""
    @Published private(set) var hasKey = false
    @Published private(set) var message: String?
    @Published private(set) var isTesting = false

    private let runtime: RemoteInferenceRuntime
    private var preferences: RemoteInferencePreferences { runtime.preferences }
    /// Brings the engine in step with what was just changed.
    var onChange: () -> Void = {}

    init(runtime: RemoteInferenceRuntime) {
        self.runtime = runtime
        read()
    }

    private func read() {
        choice = preferences.choice
        consented = choice.map(preferences.isConsented) ?? false
        modelName = choice.map { preferences.model(for: $0) } ?? ""
    }

    /// Looks up whether a key is saved; the key itself is never shown again.
    func refresh() async {
        guard let kind = choice else { hasKey = false; return }
        let found = await runtime.keys.key(for: kind) != nil
        if kind == choice { hasKey = found }
    }

    private func changed() {
        message = nil
        read()
        onChange()
    }

    func choose(_ kind: RemoteProviderKind?) {
        preferences.choice = kind
        hasKey = false
        changed()
        Task { await refresh() }
    }

    func setConsent(_ granted: Bool) {
        guard let choice else { return }
        preferences.setConsent(granted, for: choice)
        changed()
    }

    func setModel(_ name: String) {
        guard let choice, name != modelName else { return }
        preferences.setModel(name, for: choice)
        changed()
    }

    func saveKey(_ key: String) async {
        let key = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let kind = choice, !key.isEmpty else { return }
        do {
            try await runtime.keys.set(key, for: kind)
            message = nil
        } catch {
            message = "The key couldn't be saved in your keychain."
        }
        await refresh()
    }

    func removeKey() async {
        guard let kind = choice else { return }
        do {
            try await runtime.keys.remove(for: kind)
            message = nil
        } catch {
            message = "The key couldn't be removed from your keychain."
        }
        await refresh()
    }

    func testConnection() async {
        guard let kind = choice else { return }
        isTesting = true
        message = nil
        let result = await runtime.testConnection()
        isTesting = false
        if kind == choice { message = RemoteInferenceText.message(result, kind: kind) }
    }
}

enum RemoteInferenceText {
    static func explanation(_ kind: RemoteProviderKind) -> String {
        "For pairs of events the rules can't settle, TimeTug sends the two titles, how far apart they start and end, and "
            + "how long they overlap to \(kind.displayName), using your API key. No notes, attendees or calendar names. "
            + "\(kind.displayName) may charge you and keeps data under its own terms."
    }

    static func consentLabel(_ kind: RemoteProviderKind) -> String { "Send these details to \(kind.displayName)" }

    static func message(_ result: RemoteTestResult, kind: RemoteProviderKind) -> String {
        let name = kind.displayName
        return switch result {
        case .succeeded: "Connected to \(name)."
        case .notConsented: "Turn on sending to \(name) first."
        case .noKey: "Add an API key first."
        case .badKey: "\(name) rejected the API key."
        case .rateLimited: "Too many requests for now. Try again in a minute."
        case .dailyLimit: "Today's limit of requests is used up. It resets tomorrow."
        case .offline: "Can't reach \(name). Check your connection."
        case .timedOut: "\(name) took too long to answer."
        case .badReply: "\(name) answered in a form TimeTug can't use. Check the model name."
        case .providerError: "\(name) returned an error. Check the model name and your account."
        }
    }
}
