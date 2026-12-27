import TimeTugKit
import XCTest
@testable import AppleIntelligenceInference
@testable import TimeTug

/// A decision provider that is never asked: tests leave inference off or the fixtures empty.
private final class SilentProvider: LocalDecisionProvider, @unchecked Sendable {
    func decide(request: LocalDecisionRequest) async -> String? { nil }
}

/// A model whose availability the test flips while the engine runs.
private final class SwitchableModel: LocalDecisionModel, @unchecked Sendable {
    private let lock = NSLock()
    private var _available: Bool
    private var _unsupported = false
    init(available: Bool) { _available = available }
    var isAvailable: Bool { get { lock.withLock { _available } } set { lock.withLock { _available = newValue } } }
    var availability: LocalModelAvailability {
        lock.withLock { _available ? .available : (_unsupported ? .unsupported : .mayRecover) }
    }
    func generate(instructions: String, prompt: String, choiceIDs: [String]) async throws -> String { "unsure" }
}

/// Answers a fixed id, optionally held until `release()` so a request can be suspended while the test changes things.
private final class ScriptedProvider: LocalDecisionProvider, @unchecked Sendable {
    private let lock = NSLock()
    private var _requests: [LocalDecisionRequest] = []
    private var held: [CheckedContinuation<Void, Never>] = []
    private var gate: Bool
    private var _answered = 0
    let answer: String?
    init(answer: String?, gated: Bool = false) { self.answer = answer; gate = gated }
    var requests: [LocalDecisionRequest] { lock.withLock { _requests } }
    var answered: Int { lock.withLock { _answered } }
    func release() {
        let waiting = lock.withLock { () -> [CheckedContinuation<Void, Never>] in
            gate = false
            defer { held = [] }
            return held
        }
        waiting.forEach { $0.resume() }
    }
    func decide(request: LocalDecisionRequest) async -> String? {
        lock.withLock { _requests.append(request) }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let open = lock.withLock { () -> Bool in
                if !gate { return true }
                held.append(continuation)
                return false
            }
            if open { continuation.resume() }
        }
        lock.withLock { _answered += 1 }
        return answer
    }
}

/// The Mac's engine and Apple Local's runtime management against the real Shared engine: both construction paths build
/// the runtime-provider engine (or the plain one on a Mac that cannot register), the provider is registered on the
/// running engine, and availability and selection change without rebuilding it.
@MainActor
final class AppleLocalEngineTests: XCTestCase {
    private func host(inference: Bool, http: any HttpTransport = FakeFeedTransport(), links: LinkBox? = nil) -> EngineHostInterfaces {
        AppConnectors.makeHost(
            credentials: FakeCredentialStore(),
            authorization: links.map { box in FakeAuthorization(prompt: { _ in ["link": box.next()] }) } ?? FakeAuthorization(),
            signIn: FakeSignIn(),
            settings: FakeSettingsStorage(EngineSettings(takeover: TakeoverSettings(), inferenceEnabled: inference, systemCalendarEnabled: false)),
            http: http, diagnostics: OSLogEngineDiagnostics(), systemCalendar: FakeSystemCalendar())
    }

    private func config(timeZone: String = "UTC") -> EngineConfig {
        let config = AppConnectors.makeConfig(dataDirectory: FakeEngineHost.temporaryDirectory(), google: nil, microsoft: nil, timeZone: timeZone)
        addTeardownBlock { try? FileManager.default.removeItem(atPath: config.dataDirectory) }
        return config
    }

    private func status(timeZone: String, runtimeProviders: Bool, inference: Bool = true) async throws -> InferenceStatus {
        let engine = try AppConnectors.makeEngineWithUTCFallback(
            config: config(timeZone: timeZone), host: host(inference: inference), runtimeProviders: runtimeProviders) { _ in }
        defer { engine.shutdown() }
        await engine.start()
        return await engine.firstPublishedState().inferenceStatus
    }

    // MARK: - Construction

    func testTheNormalPathBuildsTheRuntimeProviderEngine() async throws {
        let engine = try AppConnectors.makeEngineWithUTCFallback(
            config: config(timeZone: "Europe/Berlin"), host: host(inference: true), runtimeProviders: true) { _ in }
        defer { engine.shutdown() }
        XCTAssertNoThrow(try engine.engine.runtimeProviderSnapshot(), "an engine built with runtime providers answers the snapshot")
        XCTAssertNil(try engine.engine.runtimeProviderSnapshot().selection, "nothing is selected by default")
        XCTAssertTrue(try engine.engine.runtimeProviderSnapshot().providers.isEmpty, "nothing is registered by default")
    }

    func testTheUTCRetryPathBuildsTheSameRuntimeProviderEngine() async throws {
        var reported: [String] = []
        let engine = try AppConnectors.makeEngineWithUTCFallback(
            config: config(timeZone: "Not/A_Zone"), host: host(inference: true), runtimeProviders: true) {
            reported.append(String(describing: $0))
        }
        defer { engine.shutdown() }
        XCTAssertEqual(reported.count, 1, "the first attempt was refused and reported")
        XCTAssertNoThrow(try engine.engine.runtimeProviderSnapshot(), "the retry engine takes runtime providers too")
    }

    func testAMacThatCannotRegisterGetsThePlainRulesOnlyEngine() async throws {
        let engine = try AppConnectors.makeEngineWithUTCFallback(
            config: config(), host: host(inference: true), runtimeProviders: false) { _ in }
        defer { engine.shutdown() }
        XCTAssertThrowsError(try engine.engine.runtimeProviderSnapshot(), "no runtime interface on the plain engine")
        await engine.start()
        let status = await engine.firstPublishedState().inferenceStatus
        XCTAssertEqual(status, .noEngine, "no provider and no generator: rules-only")
    }

    func testAnEngineWithoutASelectionIsRulesOnlyWhateverIsRegistered() async throws {
        let model = SwitchableModel(available: true)
        let engine = try AppConnectors.makeEngineWithUTCFallback(
            config: config(), host: host(inference: true), runtimeProviders: true) { _ in }
        defer { engine.shutdown() }
        let runtime = AppleLocalRuntime(runtime: AppleRuntimeProvider(model: model, provider: ScriptedProvider(answer: "same")))
        runtime.attach(to: engine.engine, optedIn: false)
        await engine.start()
        let status = await engine.firstPublishedState().inferenceStatus
        XCTAssertNotEqual(status, .active(AppleIntelligence.engine), "registered and available, but not selected")
        XCTAssertNil(try engine.engine.runtimeProviderSnapshot().selection, "registration never selects")
        XCTAssertEqual(try engine.engine.runtimeProviderSnapshot().providers.count, 1)
    }

    func testInferenceOffStaysDisabledWithTheProviderRegisteredAndSelected() async throws {
        let engine = try AppConnectors.makeEngineWithUTCFallback(
            config: config(), host: host(inference: false), runtimeProviders: true) { _ in }
        defer { engine.shutdown() }
        let runtime = AppleLocalRuntime(runtime: AppleRuntimeProvider(model: SwitchableModel(available: true), provider: SilentProvider()))
        runtime.attach(to: engine.engine, optedIn: true)
        await engine.start()
        let status = await engine.firstPublishedState().inferenceStatus
        XCTAssertEqual(status, .disabled)
    }

    // MARK: - The engine really asks the typed provider (and only it)

    /// Two feeds with one near-identical look-alike each: different titles, same slot, so the rules cannot merge them
    /// and the engine has to ask a model. The only text-model route the app builds is the typed provider.
    private final class PairTransport: HttpTransport, @unchecked Sendable {
        // Already under way: the engine fetches only to just past midnight UTC, so a later start can fall outside it.
        let start = Date().addingTimeInterval(-60)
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

    /// A model that answers a fixed id, so the real `AppleLocalDecisionProvider` runs inside a real engine.
    private final class FixedModel: LocalDecisionModel, @unchecked Sendable {
        let answer: String
        init(_ answer: String) { self.answer = answer }
        var isAvailable: Bool { true }
        func generate(instructions: String, prompt: String, choiceIDs: [String]) async throws -> String { answer }
    }

    private struct PairRun {
        let engine: ObservedEngine
        let runtime: AppleLocalRuntime
        let directory: URL
        var stateFile: URL { directory.appendingPathComponent("dedup-state.json") }
    }

    /// A real engine with two look-alike feeds, the runtime provider registered before `start()` exactly as the app does.
    private func pairEngine(model: SwitchableModel, provider: any LocalDecisionProvider, optedIn: Bool = true, inference: Bool = true) async throws -> PairRun {
        let directory = FakeEngineHost.temporaryDirectory()
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let config = AppConnectors.makeConfig(dataDirectory: directory, google: nil, microsoft: nil, timeZone: "UTC")
        let engine = try AppConnectors.makeEngineWithUTCFallback(
            config: config, host: host(inference: inference, http: PairTransport(), links: LinkBox()), runtimeProviders: true) { _ in }
        addTeardownBlock { engine.shutdown() }
        let runtime = AppleLocalRuntime(runtime: AppleRuntimeProvider(model: model, provider: provider))
        runtime.attach(to: engine.engine, optedIn: optedIn)
        await engine.start()
        for count in 1...2 {
            await engine.send(.addAccount(kindId: "icalsub"))
            let added = await eventually { engine.currentState().accounts.count == count }
            _ = try XCTUnwrap(added ? true : nil, "account \(count) was added")
        }
        return PairRun(engine: engine, runtime: runtime, directory: directory)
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

    private func settle() async { try? await Task.sleep(nanoseconds: 600_000_000) }

    // MARK: - The engine asks the registered provider, and only when it is selected and available

    func testTheEngineAsksTheSelectedAvailableProviderForTheAmbiguousPair() async throws {
        let provider = ScriptedProvider(answer: "same")
        let run = try await pairEngine(model: SwitchableModel(available: true), provider: provider)
        let asked = await eventually { !provider.requests.isEmpty }
        XCTAssertTrue(asked, "the engine routed the ambiguous pair to the registered provider")
        let request = try XCTUnwrap(provider.requests.first)
        XCTAssertEqual(request.decisionId, "timetug.same_appointment.v1")
        XCTAssertEqual(request.choices.map(\.id), ["same", "different", "unsure"])
        let merged = await eventually { run.engine.currentState().events.count == 1 }
        XCTAssertTrue(merged, "the provider's `same` is what merged the pair")
    }

    func testTheRealProviderAnswersAnEngineRequestAndUnsureIsPersistedAsUnsure() async throws {
        let model = SwitchableModel(available: true)
        let real = try XCTUnwrap(AppleIntelligence.makeRuntimeProvider(model: model, slot: GenerationSlot(), isEnabled: { true }))
        let directory = FakeEngineHost.temporaryDirectory()
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let engine = try AppConnectors.makeEngineWithUTCFallback(
            config: AppConnectors.makeConfig(dataDirectory: directory, google: nil, microsoft: nil, timeZone: "UTC"),
            host: host(inference: true, http: PairTransport(), links: LinkBox()), runtimeProviders: true) { _ in }
        addTeardownBlock { engine.shutdown() }
        let runtime = AppleLocalRuntime(runtime: real)
        runtime.attach(to: engine.engine, optedIn: true)
        await engine.start()
        for count in 1...2 {
            await engine.send(.addAccount(kindId: "icalsub"))
            _ = await eventually { engine.currentState().accounts.count == count }
        }
        let stateFile = directory.appendingPathComponent("dedup-state.json")
        let saved = await eventually { FileManager.default.fileExists(atPath: stateFile.path) }
        XCTAssertTrue(saved, "`unsure` is a recorded verdict")
        XCTAssertTrue(try String(contentsOf: stateFile, encoding: .utf8).contains("\"unsure\""), "persisted as unsure")
        XCTAssertEqual(engine.currentState().events.count, 2, "unsure never merges")
    }

    func testANonVoteFromTheProviderPersistsNothing() async throws {
        let provider = ScriptedProvider(answer: nil)
        let run = try await pairEngine(model: SwitchableModel(available: true), provider: provider)
        let asked = await eventually { !provider.requests.isEmpty }
        XCTAssertTrue(asked)
        await settle()
        XCTAssertFalse(FileManager.default.fileExists(atPath: run.stateFile.path))
        XCTAssertEqual(run.engine.currentState().events.count, 2)
    }

    // MARK: - Supported but unavailable, then available, with no relaunch and no new engine

    func testSupportedButUnavailableAtStartupSendsNothingThenResumesWhenItBecomesAvailable() async throws {
        let model = SwitchableModel(available: false)
        let provider = ScriptedProvider(answer: "same")
        let run = try await pairEngine(model: model, provider: provider)
        XCTAssertEqual(try run.engine.engine.runtimeProviderSnapshot().providers.first?.models.first?.available, false,
                       "registered with the availability it really has, never faked")
        XCTAssertNotNil(try run.engine.engine.runtimeProviderSnapshot().selection, "the user's opt-in selected it")
        await settle()
        XCTAssertTrue(provider.requests.isEmpty, "no calendar data leaves while the model is unavailable")
        XCTAssertEqual(run.engine.currentState().events.count, 2, "rules-only meanwhile")

        model.isAvailable = true            // Apple Intelligence turned on / download finished
        run.runtime.recheck()               // what Settings, activation and the poll do
        XCTAssertEqual(try run.engine.engine.runtimeProviderSnapshot().providers.first?.models.first?.available, true)
        let merged = await eventually { run.engine.currentState().events.count == 1 }
        XCTAssertTrue(merged, "the unanswered pair is asked and merged on the same engine")
        XCTAssertFalse(provider.requests.isEmpty)
    }

    func testRecheckBringsAPreviouslyUnavailableProviderBackAndAnUnchangedRecheckDoesNothing() async throws {
        let model = SwitchableModel(available: false)
        let run = try await pairEngine(model: model, provider: ScriptedProvider(answer: "unsure"))
        var changes: [LocalModelAvailability] = []
        run.runtime.onAvailabilityChange = { changes.append($0) }
        run.runtime.recheck()
        run.runtime.recheck()
        XCTAssertEqual(changes, [], "nothing changed, nothing is reported")
        model.isAvailable = true
        run.runtime.recheck()
        run.runtime.recheck()
        XCTAssertEqual(changes, [.available])
        XCTAssertEqual(run.runtime.availability, .available)
    }

    func testBecomingUnavailableWhileARequestIsSuspendedDiscardsItsAnswerAndRecoveryAsksAgain() async throws {
        let model = SwitchableModel(available: true)
        let provider = ScriptedProvider(answer: "same", gated: true)
        let run = try await pairEngine(model: model, provider: provider)
        let asked = await eventually { !provider.requests.isEmpty }
        XCTAssertTrue(asked)

        model.isAvailable = false
        run.runtime.recheck()
        provider.release()                   // the stale answer arrives after availability went away
        await settle()
        XCTAssertEqual(run.engine.currentState().events.count, 2, "the stale `same` was discarded, not merged")
        XCTAssertFalse(FileManager.default.fileExists(atPath: run.stateFile.path), "and nothing was persisted for it")

        let before = provider.requests.count
        model.isAvailable = true
        run.runtime.recheck()
        let merged = await eventually { run.engine.currentState().events.count == 1 }
        XCTAssertTrue(merged, "recovery asks again and the fresh answer merges")
        XCTAssertGreaterThan(provider.requests.count, before)
    }

    // MARK: - Consent and selection stay separate

    func testRegisteredAndAvailableButNotOptedInSendsNothing() async throws {
        let provider = ScriptedProvider(answer: "same")
        let run = try await pairEngine(model: SwitchableModel(available: true), provider: provider, optedIn: false, inference: true)
        await settle()
        XCTAssertNil(try run.engine.engine.runtimeProviderSnapshot().selection)
        XCTAssertTrue(provider.requests.isEmpty, "an unselected provider receives no calendar data")
        XCTAssertEqual(run.engine.currentState().events.count, 2)
    }

    func testConsentOffSendsNothingEvenWhenSelectedAndAvailable() async throws {
        let provider = ScriptedProvider(answer: "same")
        let run = try await pairEngine(model: SwitchableModel(available: true), provider: provider, optedIn: true, inference: false)
        await settle()
        XCTAssertTrue(provider.requests.isEmpty, "consent is off: rules only")
        XCTAssertEqual(run.engine.currentState().events.count, 2)
    }

    func testOptingOutCancelsWhatIsSuspendedAndItsLateAnswerIsDiscarded() async throws {
        let provider = ScriptedProvider(answer: "same", gated: true)
        let run = try await pairEngine(model: SwitchableModel(available: true), provider: provider)
        let asked = await eventually { !provider.requests.isEmpty }
        XCTAssertTrue(asked)
        run.runtime.setOptedIn(false)
        XCTAssertNil(try run.engine.engine.runtimeProviderSnapshot().selection)
        provider.release()
        await settle()
        XCTAssertEqual(run.engine.currentState().events.count, 2, "a late answer after deselection changes nothing")
        XCTAssertFalse(FileManager.default.fileExists(atPath: run.stateFile.path))
    }

    func testOptingInLaterSelectsAndAsks() async throws {
        let provider = ScriptedProvider(answer: "same")
        let run = try await pairEngine(model: SwitchableModel(available: true), provider: provider, optedIn: false)
        await settle()
        XCTAssertTrue(provider.requests.isEmpty)
        run.runtime.setOptedIn(true)
        let merged = await eventually { run.engine.currentState().events.count == 1 }
        XCTAssertTrue(merged)
    }

    // MARK: - A cached verdict never outranks availability

    func testAnAvailabilityFlipIsCheckedBeforeCacheReuseAndTheCacheServesTheRecovery() async throws {
        let model = SwitchableModel(available: true)
        let provider = ScriptedProvider(answer: "same")
        let run = try await pairEngine(model: model, provider: provider)
        let merged = await eventually { run.engine.currentState().events.count == 1 }
        XCTAssertTrue(merged)
        let asks = provider.requests.count

        model.isAvailable = false
        run.runtime.recheck()
        let apart = await eventually { run.engine.currentState().events.count == 2 }
        XCTAssertTrue(apart, "unavailable: the cached `same` is not applied, the pair is rules-only again")

        model.isAvailable = true
        run.runtime.recheck()
        let again = await eventually { run.engine.currentState().events.count == 1 }
        XCTAssertTrue(again, "available again: merged once more")
        XCTAssertEqual(provider.requests.count, asks, "from the cache, not by asking the model again")
    }

    // MARK: - Runtime provider addition and removal

    func testASecondProviderCanBeAddedToTheRunningEngineWithoutBeingSelectedOrAsked() async throws {
        let apple = ScriptedProvider(answer: "same")
        let run = try await pairEngine(model: SwitchableModel(available: true), provider: apple, optedIn: false)
        let other = ScriptedProvider(answer: "same")
        try run.engine.engine.registerRuntimeProvider(
            provider: RuntimeProviderRegistration(
                providerId: "synthetic", revision: 0, onDevice: true,
                models: [RuntimeModelRegistration(modelId: "m", available: true, supported: ["timetug.same_appointment.v1"])]),
            callback: other)
        let snapshot = try run.engine.engine.runtimeProviderSnapshot()
        XCTAssertEqual(snapshot.providers.map(\.providerId), ["apple-intelligence", "synthetic"])
        XCTAssertNil(snapshot.selection, "adding a provider never selects it")
        await settle()
        XCTAssertTrue(other.requests.isEmpty && apple.requests.isEmpty, "adding sends no calendar data, to either")
        XCTAssertEqual(run.engine.currentState().events.count, 2, "and is no fallback")
    }

    func testRemovingTheSelectedProviderInvalidatesItsSuspendedRequest() async throws {
        let provider = ScriptedProvider(answer: "same", gated: true)
        let run = try await pairEngine(model: SwitchableModel(available: true), provider: provider)
        let asked = await eventually { !provider.requests.isEmpty }
        XCTAssertTrue(asked)
        _ = try run.engine.engine.removeRuntimeProvider(providerId: "apple-intelligence")
        provider.release()
        await settle()
        XCTAssertEqual(run.engine.currentState().events.count, 2, "the removed provider's late answer is discarded")
        XCTAssertNil(try run.engine.engine.runtimeProviderSnapshot().selection)
    }
}
