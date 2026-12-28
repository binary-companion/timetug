import Foundation
import TimeTugKit

public enum LoopbackError: Error, Equatable {
    case couldNotOpenBrowser, timedOut, credentialPromptUnavailable
    case listenerFailed(String)
    case alreadyWaiting
}

/// Shows the authorization page to the user in a window the host controls.
public protocol AuthorizationPresenting: Sendable {
    /// Presents `url`. Returns false when it could not start (the caller then falls back to the browser).
    /// `onEnded` is called at most once when the presentation ends without the host having seen the
    /// redirect: `nil` when the completion URL (scheme `completionScheme`) was reached, an error when the
    /// user cancelled or it failed.
    func present(_ url: URL, completionScheme: String, onEnded: @escaping @Sendable (Error?) -> Void) async -> Bool
    /// Dismisses the presentation if it is still showing.
    func dismiss() async
}

/// OAuth via a loopback redirect: listens on 127.0.0.1 (ephemeral port), hands the authorization URL to the
/// host's `openURL` (TimeTug passes NSWorkspace) and returns the redirect it receives. A user cancel is
/// `HostError.Cancelled`; any other failure is a `LoopbackError`, which the engine receives as `HostError.Failed`.
public final class LoopbackAuthorizationInteraction: TimeTugKit.AuthorizationInteraction, Sendable {
    public typealias OpenURL = @Sendable (URL) async -> Bool
    public typealias PromptCredentials = @Sendable ([CredentialField]) async throws -> [String: String]

    private let openURL: OpenURL
    private let prompt: PromptCredentials?
    private let presenter: (any AuthorizationPresenting)?
    private let completionScheme: String
    private let timeout: Duration
    private let requestTimeout: Duration

    public init(openURL: @escaping OpenURL, promptCredentials: PromptCredentials? = nil,
                presenter: (any AuthorizationPresenting)? = nil, completionScheme: String = "timetug-oauth",
                timeout: Duration = .seconds(300), requestTimeout: Duration = .seconds(5)) {
        self.openURL = openURL
        self.prompt = promptCredentials
        self.presenter = presenter
        self.completionScheme = completionScheme
        self.timeout = timeout
        self.requestTimeout = requestTimeout
    }

    public func beginOauthRedirect() async throws -> OAuthRedirectHandle {
        let session = try await LoopbackSession.start(openURL: openURL, presenter: presenter, completionScheme: completionScheme,
                                                      timeout: timeout, requestTimeout: requestTimeout)
        return OAuthRedirectHandle(session: session)
    }

    public func promptCredentials(fields: [CredentialField]) async throws -> [String: String] {
        guard let prompt else { throw LoopbackError.credentialPromptUnavailable }
        return try await prompt(fields)
    }
}
