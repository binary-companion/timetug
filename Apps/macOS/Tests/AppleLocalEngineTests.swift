import AppleIntelligenceInference
import TimeTugKit
import XCTest
@testable import TimeTug

/// A decision provider that is never asked: tests leave inference off or the fixtures empty.
private final class SilentProvider: LocalDecisionProvider, @unchecked Sendable {
    func decide(request: LocalDecisionRequest) async -> String? { nil }
}

/// A legacy generator that must never be reached through the typed route.
private final class TripwireGenerator: TextGenerator, @unchecked Sendable {
    func availability() async -> TextGeneratorAvailability { .available(AppleIntelligence.engine) }
    func generate(instructions: String, prompt: String) async throws -> String { throw HostError.Denied }
}

/// Both engine construction paths (normal and the UTC retry) go through `AppConnectors.makeEngine`, which registers the
/// typed Apple provider and no text generator. The registration is read once, so each case builds its own engine.
final class AppleLocalEngineTests: XCTestCase {
    private func setup(available: Bool) -> AppleLocalDecisionSetup {
        AppleLocalDecisionSetup(
            registration: LocalDecisionRegistration(
                providerId: "apple-intelligence", modelId: "apple-foundation-models-system", available: available,
                onDevice: true, supported: ["timetug.same_appointment.v1"]),
            provider: SilentProvider())
    }

    private func status(timeZone: String, setup: AppleLocalDecisionSetup?, inference: Bool = true) async throws -> InferenceStatus {
        var config = AppConnectors.makeConfig(dataDirectory: FakeEngineHost.temporaryDirectory(), google: nil, microsoft: nil, timeZone: timeZone)
        addTeardownBlock { try? FileManager.default.removeItem(atPath: config.dataDirectory) }
        let settings = FakeSettingsStorage(EngineSettings(takeover: TakeoverSettings(), inferenceEnabled: inference, systemCalendarEnabled: false))
        let host = AppConnectors.makeHost(
            credentials: FakeCredentialStore(), authorization: FakeAuthorization(), signIn: FakeSignIn(), settings: settings,
            http: FakeFeedTransport(), diagnostics: OSLogEngineDiagnostics(), systemCalendar: FakeSystemCalendar())
        let engine = try AppConnectors.makeEngineWithUTCFallback(config: config, host: host, localDecision: setup) { _ in }
        defer { engine.shutdown() }
        await engine.start()
        return await engine.firstPublishedState().inferenceStatus
    }

    func testTheNormalPathRegistersTheTypedProvider() async throws {
        let status = try await status(timeZone: "Europe/Berlin", setup: setup(available: true))
        XCTAssertNotEqual(status, .noEngine, "a typed provider was registered")
        XCTAssertNotEqual(status, .disabled)
    }

    func testTheUTCRetryPathRegistersTheSameTypedProvider() async throws {
        var reported: [String] = []
        let refused = "Not/A_Zone"
        var config = AppConnectors.makeConfig(dataDirectory: FakeEngineHost.temporaryDirectory(), google: nil, microsoft: nil, timeZone: refused)
        addTeardownBlock { try? FileManager.default.removeItem(atPath: config.dataDirectory) }
        let host = AppConnectors.makeHost(
            credentials: FakeCredentialStore(), authorization: FakeAuthorization(), signIn: FakeSignIn(),
            settings: FakeSettingsStorage(EngineSettings(takeover: TakeoverSettings(), inferenceEnabled: true, systemCalendarEnabled: false)),
            http: FakeFeedTransport(), diagnostics: OSLogEngineDiagnostics(), systemCalendar: FakeSystemCalendar())
        let engine = try AppConnectors.makeEngineWithUTCFallback(config: config, host: host, localDecision: setup(available: true)) {
            reported.append(String(describing: $0))
        }
        defer { engine.shutdown() }
        XCTAssertEqual(reported.count, 1, "the first attempt was refused and reported")
        await engine.start()
        let status = await engine.firstPublishedState().inferenceStatus
        XCTAssertNotEqual(status, .noEngine, "the retry engine has the typed provider too")
        _ = config.timeZone
    }

    func testWithoutASetupTheEngineHasNoTextModelAtAll() async throws {
        let status = try await status(timeZone: "Europe/Berlin", setup: nil)
        XCTAssertEqual(status, .noEngine, "no provider and no generator: rules-only")
    }

    func testAnUnavailableRegistrationIsRulesOnly() async throws {
        let status = try await status(timeZone: "Europe/Berlin", setup: setup(available: false))
        // Shared 3.2.0 reports an ineligible registration as having no engine: rules-only, nothing sent.
        XCTAssertEqual(status, .noEngine, "unavailable snapshot: the engine never routes")
        XCTAssertFalse(status.isAvailableOnThisMac)
    }

    func testInferenceOffStaysDisabledWithTheProviderRegistered() async throws {
        let status = try await status(timeZone: "Europe/Berlin", setup: setup(available: true), inference: false)
        XCTAssertEqual(status, .disabled)
    }

    func testTheHostNeverCarriesALegacyTextGenerator() {
        let host = AppConnectors.makeHost(
            credentials: FakeCredentialStore(), authorization: FakeAuthorization(), signIn: FakeSignIn(),
            settings: FakeSettingsStorage(), http: FakeFeedTransport(), diagnostics: OSLogEngineDiagnostics(),
            systemCalendar: FakeSystemCalendar())
        XCTAssertNil(host.textGenerator)
        _ = TripwireGenerator.self
    }
}
