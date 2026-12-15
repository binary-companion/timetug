import AppleIntelligenceInference
import EventKitSource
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
    //
    // In 2.1.11 `EngineConfig` carried `textGeneration` and `systemCalendar` flags and the engine refused any adapter that
    // disagreed with its flag, both ways ("a TextGenerator was passed but textGeneration is off", "systemCalendar is on
    // but no SystemCalendarSource was passed", ...). That was run against the published 2.1.11 package for all four
    // mismatches, and both agreeing combinations were accepted. In 3.0 the flags are gone and the adapters are the only
    // declaration, which the two tests below at the end of this section check against a real engine.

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

    /// A real engine started with the Mac's host and both optional features switched on in the settings, so what it
    /// reports depends on whether the adapters were actually passed. Construction succeeding proves nothing: the
    /// engine accepts a host with every optional adapter omitted. Returns the first state `until` accepts, or the last
    /// one seen after five seconds.
    private func state(textGenerator: (any TextGenerator)?, systemCalendar: any SystemCalendarSource,
                       until accept: @escaping @Sendable (EngineState) -> Bool = { _ in true }) async throws -> EngineState {
        var config = config(google: google, microsoft: microsoft)
        config.dataDirectory = FakeEngineHost.temporaryDirectory().path
        addTeardownBlock { try? FileManager.default.removeItem(atPath: config.dataDirectory) }
        let settings = FakeSettingsStorage(EngineSettings(takeover: TakeoverSettings(), inferenceEnabled: true, systemCalendarEnabled: true))
        let host = AppConnectors.makeHost(
            credentials: FakeCredentialStore(), authorization: FakeAuthorization(), signIn: FakeSignIn(), settings: settings,
            http: FakeFeedTransport(), diagnostics: OSLogEngineDiagnostics(), textGenerator: textGenerator,
            systemCalendar: systemCalendar)
        let engine = try ObservedEngine { observer in try Engine(config: config, host: host, observer: observer) }
        defer { engine.shutdown() }
        await engine.start()
        let deadline = Task { try await Task.sleep(for: .seconds(5)); engine.shutdown() }
        defer { deadline.cancel() }
        var last = engine.currentState()
        for await state in engine.states where state.revision > 0 {
            last = state
            if accept(state) { break }
        }
        return last
    }

    private static let markerCalendar = CalendarDescriptor(
        id: "marker-1", title: "Marker calendar", colorHex: nil,
        permissions: CalendarPermissions(canViewDetails: true, canEdit: false, canShare: nil, canViewPrivate: nil),
        isDefault: nil, timeZone: nil, accountName: nil, kind: .standard, defaultReminders: nil, service: .eventKit,
        provider: nil, supportedAvailabilities: nil)

    func testTheEngineReportsTheTextModelOnlyWhenTheHostPassedOne() async throws {
        let without = try await state(textGenerator: nil, systemCalendar: FakeSystemCalendar())
        XCTAssertEqual(without.inferenceStatus, .noEngine, "no text generator passed: the engine has no inference engine")
        let with = try await state(textGenerator: FakeTextGenerator(), systemCalendar: FakeSystemCalendar())
        XCTAssertNotEqual(with.inferenceStatus, .noEngine, "a text generator was passed, whether or not it is ready yet")
    }

    func testTheEngineReadsTheSystemCalendarTheHostPassed() async throws {
        let seen = try await state(textGenerator: nil, systemCalendar: FakeSystemCalendar(calendars: [Self.markerCalendar])) {
            $0.calendars.contains { $0.calendarId == "marker-1" }
        }
        XCTAssertEqual(seen.calendars.map(\.calendarId), ["marker-1"], "the passed system source's calendars reach the engine")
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

/// What `AppCoordinator` hands the engine: the wiring between the coordinator and `AppConnectors.makeHost`.
@MainActor
final class AppCoordinatorHostWiringTests: XCTestCase {
    func testTheEngineHostCarriesTheCoordinatorsTextModelAndSystemCalendar() {
        let calendar = FakeSystemCalendar()
        let generator = FakeTextGenerator()
        let coordinator = AppCoordinator(textGenerator: { generator }, systemCalendar: calendar)
        let host = coordinator.makeEngineHost()
        XCTAssertTrue(host.textGenerator === generator, "the text model this Mac has must reach the engine")
        XCTAssertTrue(host.systemCalendar === calendar, "the EventKit source must reach the engine")
    }

    func testAMacWithoutATextModelPassesNone() {
        let coordinator = AppCoordinator(textGenerator: { nil }, systemCalendar: FakeSystemCalendar())
        XCTAssertNil(coordinator.makeEngineHost().textGenerator)
    }

    func testTheDefaultsAreThisMacsAppleIntelligenceAndEventKit() {
        let coordinator = AppCoordinator()
        let host = coordinator.makeEngineHost()
        XCTAssertTrue(host.systemCalendar is EventKitSource)
        XCTAssertEqual(host.textGenerator == nil, AppleIntelligence.makeTextGenerator() == nil)
    }
}
