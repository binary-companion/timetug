import TimeTugKit
import XCTest
@testable import TimeTug

/// `AppConnectors` no longer registers connector kinds; it builds the `EngineConfig` that turns them on. These tests pin
/// what the registry tests pinned: Google and Microsoft are offered only when the build has their client, iCloud,
/// CalDAV and the iCal link always, Apple Calendar through the system source.
final class AppConnectorsTests: XCTestCase {
    private let directory = URL(fileURLWithPath: "/tmp/TimeTug-config-test", isDirectory: true)
    private let google = GoogleClient(id: "i", secret: "s")
    private let microsoft = MicrosoftClient(id: "m")

    private func config(google: GoogleClient? = nil, microsoft: MicrosoftClient? = nil) -> EngineConfig {
        AppConnectors.makeConfig(dataDirectory: directory, google: google, microsoft: microsoft, timeZone: "Europe/Berlin")
    }

    /// The Mac's host services with fakes for everything the engine does not need here.
    private func host(diagnostics: (any DiagnosticSink)? = nil, textGenerator: (any TextGenerator)? = nil,
                      systemCalendar: any SystemCalendarSource = FakeSystemCalendar()) -> EngineHostInterfaces {
        AppConnectors.makeHost(
            credentials: FakeCredentialStore(), authorization: FakeAuthorization(), signIn: FakeSignIn(),
            settings: FakeSettingsStorage(), http: FakeFeedTransport(), diagnostics: diagnostics ?? OSLogEngineDiagnostics(),
            textGenerator: textGenerator, systemCalendar: systemCalendar)
    }

    func testGoogleIsConfiguredOnlyWhenTheBuildHasAClient() {
        XCTAssertNil(config().googleClient)
        XCTAssertEqual(config(google: google).googleClient, google)
    }

    func testMicrosoftIsConfiguredOnlyWhenTheBuildHasAClient() {
        XCTAssertNil(config().microsoftClient)
        XCTAssertEqual(config(microsoft: microsoft).microsoftClient, microsoft)
    }

    func testEachClientIsIndependentOfTheOther() {
        XCTAssertNil(config(google: google).microsoftClient)
        XCTAssertNil(config(microsoft: microsoft).googleClient)
        let both = config(google: google, microsoft: microsoft)
        XCTAssertEqual(both.googleClient, google)
        XCTAssertEqual(both.microsoftClient, microsoft)
    }

    func testTheFixedPartOfTheConfiguration() {
        let config = config()
        XCTAssertEqual(config.dataDirectory, directory.path)
        XCTAssertEqual(config.platform, .macos)
        XCTAssertEqual(config.timeZone, "Europe/Berlin")
        XCTAssertEqual(config.icalDaysBack, 3)
        XCTAssertEqual(config.icalDaysAhead, 7)
    }

    // MARK: Capabilities are the adapters the Mac passes (timetug-shared 3.0: no EngineConfig flags)

    func testTheHostAlwaysPassesTheEventKitSourceAndTheDiagnosticsSink() {
        let calendar = FakeSystemCalendar()
        let diagnostics = OSLogEngineDiagnostics()
        let host = host(diagnostics: diagnostics, systemCalendar: calendar)
        XCTAssertTrue(host.systemCalendar === calendar, "Apple Calendar is always offered through the EventKit source")
        XCTAssertTrue(host.diagnostics === diagnostics)
    }

    func testTheHostNeverPassesAnExternalTokenBroker() {
        XCTAssertNil(host().externalTokens, "the Mac has no account broker; Microsoft signs in through the browser")
        XCTAssertNil(host(textGenerator: FakeTextGenerator()).externalTokens)
    }

    func testTheTextGeneratorIsPassedOnlyWhenThisMacHasOne() {
        XCTAssertNil(host(textGenerator: nil).textGenerator)
        let generator = FakeTextGenerator()
        XCTAssertTrue(host(textGenerator: generator).textGenerator === generator)
    }

    /// 2.x refused a system calendar source or text model that the configuration did not also announce with a flag.
    /// The engine now takes the adapters as they are.
    func testTheEngineAcceptsTheMacHostWithEveryOptionalAdapterAndNoFlags() async throws {
        var config = config(google: google, microsoft: microsoft)
        config.dataDirectory = FakeEngineHost.temporaryDirectory().path
        addTeardownBlock { try? FileManager.default.removeItem(atPath: config.dataDirectory) }
        let host = host(textGenerator: FakeTextGenerator())
        let engine = try ObservedEngine { observer in try Engine(config: config, host: host, observer: observer) }
        defer { engine.shutdown() }
        await engine.start()
        let kinds = await engine.firstPublishedState().availableAccountKinds
        XCTAssertEqual(Set(kinds.map(\.id)), ["google", "microsoft", "icloud", "caldav", "icalsub"],
                       "no brokered Microsoft kind without an external token source")
    }

    func testTheTimeZoneDefaultsToTheSystemZone() {
        let config = AppConnectors.makeConfig(dataDirectory: directory, google: nil, microsoft: nil)
        XCTAssertEqual(config.timeZone, TimeZone.current.identifier)
    }

    func testTheDataDirectoryIsTheAppSupportDirectory() {
        let config = AppConnectors.makeConfig(dataDirectory: AppSupportFiles.directory(), google: nil, microsoft: nil)
        XCTAssertEqual(config.dataDirectory, AppSupportFiles.directory().path)
    }

    // MARK: The engine reads the configuration the way the registry used to be built

    /// A real engine on a throwaway directory with fake host interfaces (no system calendar source), for the kinds it offers.
    private func offeredKinds(_ config: EngineConfig) async throws -> [AccountKindInfo] {
        var config = config
        config.dataDirectory = FakeEngineHost.temporaryDirectory().path
        addTeardownBlock { try? FileManager.default.removeItem(atPath: config.dataDirectory) }
        let engine = try ObservedEngine { observer in
            try Engine(config: config, host: FakeEngineHost.interfaces(), observer: observer)
        }
        defer { engine.shutdown() }
        await engine.start()
        // The engine publishes its kinds with its first state, which can arrive after `start()` returns.
        return await engine.firstPublishedState().availableAccountKinds
    }

    func testWithoutClientsGoogleAndMicrosoftAreListedAsUnconfigured() async throws {
        let kinds = try await offeredKinds(config())
        let unconfigured = kinds.filter { !$0.isConfigured }.map(\.id)
        XCTAssertEqual(Set(unconfigured), ["google", "microsoft"])
        XCTAssertEqual(Set(kinds.filter(\.isConfigured).map(\.id)), ["icloud", "caldav", "icalsub"])
    }

    func testWithClientsEveryKindIsConfigured() async throws {
        let kinds = try await offeredKinds(config(google: google, microsoft: microsoft))
        XCTAssertTrue(kinds.allSatisfy(\.isConfigured))
        XCTAssertEqual(Set(kinds.map(\.id)), ["google", "microsoft", "icloud", "caldav", "icalsub"])
    }

    func testICloudCalDAVAndTheICalLinkSignInWithTheCredentialSheet() async throws {
        let kinds = try await offeredKinds(config())
        for id in ["icloud", "caldav", "icalsub"] {
            XCTAssertEqual(kinds.first { $0.id == id }?.authorization, .password, id)
        }
        XCTAssertEqual(kinds.first { $0.id == "icloud" }?.displayName, "iCloud")
        XCTAssertEqual(kinds.first { $0.id == "caldav" }?.displayName, "Other CalDAV")
        XCTAssertEqual(kinds.first { $0.id == "icalsub" }?.displayName, "iCal link")
        XCTAssertEqual(kinds.first { $0.id == "google" }?.authorization, .oauth)
    }
}
