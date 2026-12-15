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
    /// lines go to `diagnostics`; the text model is passed only when this Mac has one (`AppleIntelligence`); the Mac has
    /// no account broker, so `externalTokens` stays empty and Microsoft signs in through the browser.
    static func makeHost(
        credentials: any CredentialStore, authorization: any AuthorizationInteraction, signIn: any SignInPrompting,
        settings: any SettingsStorage, http: any HttpTransport, diagnostics: any DiagnosticSink,
        textGenerator: (any TextGenerator)?, systemCalendar: any SystemCalendarSource
    ) -> EngineHostInterfaces {
        EngineHostInterfaces(
            credentials: credentials, authorization: authorization, signIn: signIn, settings: settings, http: http,
            diagnostics: diagnostics, textGenerator: textGenerator, externalTokens: nil, systemCalendar: systemCalendar)
    }
}
