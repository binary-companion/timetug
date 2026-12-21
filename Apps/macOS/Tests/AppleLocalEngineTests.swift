import TimeTugKit
import XCTest
@testable import AppleIntelligenceInference
@testable import TimeTug

/// A decision provider that is never asked: tests leave inference off or the fixtures empty.
private final class SilentProvider: LocalDecisionProvider, @unchecked Sendable {
    func decide(request: LocalDecisionRequest) async -> String? { nil }
}

/// Both engine construction paths (normal and the UTC retry) go through `AppConnectors.makeEngine`, which registers the
/// typed Apple provider and no text generator. The registration is read once, so each case builds its own engine.
final class AppleLocalEngineTests: XCTestCase {
    private func setup(available: Bool, provider: any LocalDecisionProvider = SilentProvider()) -> AppleLocalDecisionSetup {
        AppleLocalDecisionSetup(
            registration: LocalDecisionRegistration(
                providerId: "apple-intelligence", modelId: "apple-foundation-models-system", available: available,
                onDevice: true, supported: ["timetug.same_appointment.v1"]),
            provider: provider, availability: available ? .available : .mayRecover)
    }

    private func status(timeZone: String, setup: AppleLocalDecisionSetup?, inference: Bool = true) async throws -> InferenceStatus {
        let config = AppConnectors.makeConfig(dataDirectory: FakeEngineHost.temporaryDirectory(), google: nil, microsoft: nil, timeZone: timeZone)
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
        let config = AppConnectors.makeConfig(dataDirectory: FakeEngineHost.temporaryDirectory(), google: nil, microsoft: nil, timeZone: refused)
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

    // MARK: - The engine really asks the typed provider (and only it)

    /// Two feeds with one near-identical look-alike each: different titles, same slot, so the rules cannot merge them
    /// and the engine has to ask a model. The only text-model route the app builds is the typed provider.
    private final class PairTransport: HttpTransport, @unchecked Sendable {
        let start = Date().addingTimeInterval(3600)
        func send(request: HttpRequest) async throws -> HttpResponse {
            let id = request.url.lastPathComponent
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = TimeZone(identifier: "UTC")
            formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
            let title = id == "2.ics" ? "Team sync" : "Standup"
            let text = [
                "BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//test//EN", "BEGIN:VEVENT", "UID:\(id)@example.invalid",
                "DTSTAMP:20261114T100000Z", "DTSTART:\(formatter.string(from: start))",
                "DTEND:\(formatter.string(from: start.addingTimeInterval(1800)))", "SUMMARY:\(title)", "END:VEVENT",
                "END:VCALENDAR",
            ].joined(separator: "\r\n") + "\r\n"
            return HttpResponse(status: 200, headers: ["content-type": "text/calendar"], body: Data(text.utf8))
        }
    }

    private final class RecordingProvider: LocalDecisionProvider, @unchecked Sendable {
        private let lock = NSLock()
        private var _requests: [LocalDecisionRequest] = []
        let answer: String?
        init(answer: String?) { self.answer = answer }
        var requests: [LocalDecisionRequest] { lock.withLock { _requests } }
        func decide(request: LocalDecisionRequest) async -> String? {
            lock.withLock { _requests.append(request) }
            return answer
        }
    }

    /// A model that answers a fixed id, so the real `AppleLocalDecisionProvider` runs inside a real engine.
    private final class FixedModel: LocalDecisionModel, @unchecked Sendable {
        let answer: String
        init(_ answer: String) { self.answer = answer }
        var isAvailable: Bool { true }
        func generate(instructions: String, prompt: String, choiceIDs: [String]) async throws -> String { answer }
    }

    private struct PairRun {
        let engine: ObservedEngine
        let directory: URL
        var stateFile: URL { directory.appendingPathComponent("dedup-state.json") }
    }

    private func pairEngine(setup: AppleLocalDecisionSetup) async throws -> PairRun {
        let directory = FakeEngineHost.temporaryDirectory()
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let config = AppConnectors.makeConfig(dataDirectory: directory, google: nil, microsoft: nil, timeZone: "UTC")
        let links = LinkBox()
        let host = AppConnectors.makeHost(
            credentials: FakeCredentialStore(), authorization: FakeAuthorization(prompt: { _ in ["link": links.next()] }),
            signIn: FakeSignIn(),
            settings: FakeSettingsStorage(EngineSettings(takeover: TakeoverSettings(), inferenceEnabled: true, systemCalendarEnabled: false)),
            http: PairTransport(), diagnostics: OSLogEngineDiagnostics(), systemCalendar: FakeSystemCalendar())
        let engine = try AppConnectors.makeEngineWithUTCFallback(config: config, host: host, localDecision: setup) { _ in }
        addTeardownBlock { engine.shutdown() }
        await engine.start()
        for count in 1...2 {
            await engine.send(.addAccount(kindId: "icalsub"))
            let added = await eventually { engine.currentState().accounts.count == count }
            try XCTUnwrap(added ? true : nil, "account \(count) was added")
        }
        return PairRun(engine: engine, directory: directory)
    }

    /// One host per account: the engine keys iCal accounts by host.
    private final class LinkBox: @unchecked Sendable {
        private let lock = NSLock()
        private var n = 0
        func next() -> String { lock.withLock { n += 1; return "https://feed\(n).example.com/\(n).ics" } }
    }

    private func eventually(_ timeout: TimeInterval = 20, _ condition: @Sendable () -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        return condition()
    }

    func testTheEngineAsksTheRegisteredProviderForTheAmbiguousPair() async throws {
        let provider = RecordingProvider(answer: "same")
        let run = try await pairEngine(setup: setup(available: true, provider: provider))
        let asked = await eventually { !provider.requests.isEmpty }
        XCTAssertTrue(asked, "the engine routed the ambiguous pair to the typed provider")
        let request = try XCTUnwrap(provider.requests.first)
        XCTAssertEqual(request.decisionId, "timetug.same_appointment.v1")
        XCTAssertEqual(request.choices.map(\.id), ["same", "different", "unsure"])
        let merged = await eventually { run.engine.currentState().events.count == 1 }
        XCTAssertTrue(merged, "the provider's `same` is what merged the pair")
    }

    func testTheRealProviderAnswersAnEngineRequestAndUnsureIsPersistedAsUnsure() async throws {
        let setup = AppleIntelligence.makeLocalDecision(model: FixedModel("unsure"), slot: GenerationSlot(), isEnabled: { true })
        let run = try await pairEngine(setup: setup)
        let saved = await eventually { FileManager.default.fileExists(atPath: run.stateFile.path) }
        XCTAssertTrue(saved, "`unsure` is a recorded verdict")
        let text = try String(contentsOf: run.stateFile, encoding: .utf8)
        XCTAssertTrue(text.contains("\"unsure\""), "persisted as unsure, not as a merge or a non-vote")
        XCTAssertEqual(run.engine.currentState().events.count, 2, "unsure never merges")
    }

    func testANonVoteFromTheProviderPersistsNothing() async throws {
        let provider = RecordingProvider(answer: nil)
        let run = try await pairEngine(setup: setup(available: true, provider: provider))
        let asked = await eventually { !provider.requests.isEmpty }
        XCTAssertTrue(asked)
        try await Task.sleep(nanoseconds: 500_000_000)
        XCTAssertFalse(FileManager.default.fileExists(atPath: run.stateFile.path))
        XCTAssertEqual(run.engine.currentState().events.count, 2)
    }
}
