import Foundation
import TimeTugKit

/// What the engine is told about this build. Connector kinds are no longer registered by the host: the engine owns
/// them. A kind whose client is absent (a build without an OAuth client id) is listed by the engine as unconfigured, as
/// the Accounts pane always showed it. Optional capabilities are the adapters passed in `makeHost` (timetug-shared 3.0
/// has no flags for them): passing one offers it, independent of permission or model readiness.
enum AppConnectors {
    /// Days of an iCal link kept before today and after it (unchanged from the Swift engine).
    static let icalDaysBack: UInt32 = 3
    static let icalDaysAhead: UInt32 = 7

    static func makeConfig(
        dataDirectory: URL, google: GoogleClient?, microsoft: MicrosoftClient?,
        timeZone: String = TimeZone.current.identifier
    ) -> EngineConfig {
        EngineConfig(
            dataDirectory: dataDirectory.path, platform: .macos, googleClient: google, microsoftClient: microsoft,
            timeZone: timeZone,
            icalDaysBack: icalDaysBack, icalDaysAhead: icalDaysAhead)
    }

    /// The engine's host services. Apple Calendar is always offered through `systemCalendar` (EventKit) and the log
    /// lines go to `diagnostics`; no `TextGenerator` is ever passed: the text model is the typed local decision provider
    /// (see `makeEngine`). The Mac has no account broker, so `externalTokens` stays empty and Microsoft signs in through the browser.
    static func makeHost(
        credentials: any CredentialStore, authorization: any AuthorizationInteraction, signIn: any SignInPrompting,
        settings: any SettingsStorage, http: any HttpTransport, diagnostics: any DiagnosticSink,
        systemCalendar: any SystemCalendarSource
    ) -> EngineHostInterfaces {
        EngineHostInterfaces(
            credentials: credentials, authorization: authorization, signIn: signIn, settings: settings, http: http,
            diagnostics: diagnostics, textGenerator: nil, externalTokens: nil, systemCalendar: systemCalendar)
    }

    /// The engine for this Mac. A Mac that can register Apple's on-device model gets an engine built by
    /// `newWithRuntimeProviders`: it starts with no provider and is rules-only until the app registers one and the user
    /// selects it, and availability changes later without rebuilding it (`AppleLocalRuntime`). A Mac that cannot run
    /// the model at all gets the plain engine, which has no text model.
    static func makeEngine(
        config: EngineConfig, host: EngineHostInterfaces, observer: EngineObserver, runtimeProviders: Bool
    ) throws -> Engine {
        guard runtimeProviders else { return try Engine(config: config, host: host, observer: observer) }
        return try Engine.newWithRuntimeProviders(config: config, host: host, observer: observer)
    }

    /// Both construction paths use `makeEngine` the same way. A configuration the engine refuses (the only one
    /// that can differ between Macs is the system time zone's name) is reported to `onRefused` and retried in UTC rather
    /// than leaving the app without an engine; a second refusal is thrown.
    static func makeEngineWithUTCFallback(
        config: EngineConfig, host: EngineHostInterfaces, runtimeProviders: Bool,
        onRefused: (any Error) -> Void
    ) throws -> ObservedEngine {
        do {
            return try ObservedEngine { try makeEngine(config: config, host: host, observer: $0, runtimeProviders: runtimeProviders) }
        } catch {
            onRefused(error)
            var retry = config
            retry.timeZone = "UTC"
            return try ObservedEngine { try makeEngine(config: retry, host: host, observer: $0, runtimeProviders: runtimeProviders) }
        }
    }
}
