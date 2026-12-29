import TimeTugKit
import XCTest
@testable import AppleIntelligenceInference
@testable import TimeTug

private let secret = "sk-test-DO-NOT-LEAK-0123456789"

/// Stands in for the network: records every request and answers from a script. No test reaches a real provider.
final class FakeRemoteHTTP: @unchecked Sendable {
    private let lock = NSLock()
    private var _requests: [URLRequest] = []
    private var _result: Result<(Int, Data), URLError> = .success((200, Data()))
    var requests: [URLRequest] { lock.withLock { _requests } }
    private var _hang = false
    private var _cancelled = 0
    /// When set, a request stays in flight until its task is cancelled.
    var hang: Bool { get { lock.withLock { _hang } } set { lock.withLock { _hang = newValue } } }
    var cancelled: Int { lock.withLock { _cancelled } }
    var result: Result<(Int, Data), URLError> {
        get { lock.withLock { _result } } set { lock.withLock { _result = newValue } }
    }
    func answer(_ status: Int, _ text: String) {
        let body: [String: Any] = ["status": "completed",
                                   "output": [["type": "message", "content": [["type": "output_text", "text": text]]]]]
        result = .success((status, try! JSONSerialization.data(withJSONObject: body)))
    }
    lazy var send: RemoteHTTP = { [unowned self] request in
        lock.withLock { _requests.append(request) }
        if hang {
            do { try await Task.sleep(for: .seconds(3600)) } catch {
                lock.withLock { _cancelled += 1 }
                throw error
            }
        }
        let (status, data) = try result.get()
        return (data, HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
    }
}

final class RemoteInferenceTransportTests: XCTestCase {
    private let http = FakeRemoteHTTP()
    private let keys = RemoteKeyStore(credentials: FakeCredentialStore())

    private func transport(_ kind: RemoteProviderKind = .openAI, perMinute: Int = 20, perDay: Int = 200,
                           now: @escaping @Sendable () -> Date = Date.init) -> RemoteInferenceTransport {
        RemoteInferenceTransport(
            kind: kind, keys: keys,
            limiter: RemoteUsageLimiter(defaults: makeTemporaryDefaults("remote-inference-tests").defaults,
                                        perMinute: perMinute, perDay: perDay, now: now),
            http: http.send)
    }

    private func request(_ kind: RemoteProviderKind = .openAI) -> RemoteRequest {
        RemoteRequest(url: kind.endpoint, headers: ["content-type": "application/json"], body: Data("{}".utf8))
    }

    func testEachProviderGetsItsKeyInItsOwnHeaderAtItsOwnAddress() async throws {
        for (kind, host, header, value) in [
            (RemoteProviderKind.openAI, "api.openai.com", "Authorization", "Bearer \(secret)"),
            (.anthropic, "api.anthropic.com", "x-api-key", secret),
            (.jev, "api.typesafe.ai", "Authorization", "Bearer \(secret)"),
        ] {
            try await keys.set(secret, for: kind)
            _ = await transport(kind).send(request: request(kind))
            let sent = try XCTUnwrap(http.requests.last)
            XCTAssertEqual(sent.url?.host, host)
            XCTAssertEqual(sent.value(forHTTPHeaderField: header), value)
            XCTAssertLessThan(sent.timeoutInterval, 30, "inside the engine's deadline")
        }
    }

    func testAnotherDestinationNeverGetsTheKey() async throws {
        try await keys.set(secret, for: .openAI)
        var elsewhere = request()
        elsewhere.url = "https://example.invalid/v1/responses"
        let reply = await transport().send(request: elsewhere)
        XCTAssertEqual(reply, .failed)
        XCTAssertTrue(http.requests.isEmpty)
    }

    func testWithoutAKeyNothingIsSent() async {
        let transport = transport()
        let reply = await transport.send(request: request())
        XCTAssertEqual(reply, .failed)
        XCTAssertEqual(transport.lastIssue, .noKey)
        XCTAssertTrue(http.requests.isEmpty)
    }

    func testFailuresAreClassified() async throws {
        try await keys.set(secret, for: .openAI)
        let transport = transport()
        for (status, issue) in [(401, RemoteSendIssue.badKey), (403, .badKey), (429, .rateLimited), (500, .serverError)] {
            http.answer(status, "")
            _ = await transport.send(request: request())
            XCTAssertEqual(transport.lastIssue, issue, "status \(status)")
        }
        http.result = .failure(URLError(.notConnectedToInternet))
        let offline = await transport.send(request: request())
        XCTAssertEqual(offline, .unavailable)
        XCTAssertEqual(transport.lastIssue, .offline)
        http.result = .failure(URLError(.timedOut))
        _ = await transport.send(request: request())
        XCTAssertEqual(transport.lastIssue, .timedOut)
        http.answer(200, "")
        _ = await transport.send(request: request())
        XCTAssertNil(transport.lastIssue, "a success clears it")
    }

    func testACancelledRequestLeavesTheLastIssueAlone() async throws {
        try await keys.set(secret, for: .openAI)
        let transport = transport()
        http.answer(429, "")
        _ = await transport.send(request: request())
        XCTAssertEqual(transport.lastIssue, .rateLimited, "the control: there is an issue to keep")
        http.hang = true
        let request = request()
        let task = Task { await transport.send(request: request) }
        let asked = await eventually { [http] in http.requests.count == 2 }
        XCTAssertTrue(asked)
        task.cancel()
        let reply = await task.value
        XCTAssertEqual(reply, .failed)
        XCTAssertEqual(transport.lastIssue, .rateLimited)
    }

    func testEverySendIssueMapsToItsConnectionTestResult() {
        let mapped: [(RemoteSendIssue, RemoteTestResult)] = [
            (.noKey, .noKey), (.badKey, .badKey), (.rateLimited, .rateLimited), (.dailyLimit, .dailyLimit),
            (.offline, .offline), (.timedOut, .timedOut), (.serverError, .providerError),
        ]
        for (issue, result) in mapped {
            XCTAssertEqual(issue.testResult, result)
        }
    }

    func testTheRateLimitStopsSendingUntilTheMinuteHasPassed() async throws {
        try await keys.set(secret, for: .openAI)
        let clock = Clock()
        let transport = transport(perMinute: 2, now: { clock.now })
        for _ in 1...3 { _ = await transport.send(request: request()) }
        XCTAssertEqual(http.requests.count, 2)
        XCTAssertEqual(transport.lastIssue, .rateLimited)
        clock.advance(61)
        _ = await transport.send(request: request())
        XCTAssertEqual(http.requests.count, 3)
    }

    func testTheDailyCapHoldsAcrossTransportsAndResetsTheNextDay() async throws {
        try await keys.set(secret, for: .openAI)
        let clock = Clock()
        let defaults = makeTemporaryDefaults("remote-inference-tests").defaults
        func make() -> RemoteInferenceTransport {
            RemoteInferenceTransport(kind: .openAI, keys: keys,
                                     limiter: RemoteUsageLimiter(defaults: defaults, perMinute: 100, perDay: 1, now: { clock.now }),
                                     http: http.send)
        }
        _ = await make().send(request: request())
        let second = make()
        _ = await second.send(request: request())
        XCTAssertEqual(http.requests.count, 1)
        XCTAssertEqual(second.lastIssue, .dailyLimit)
        clock.advance(86_400)
        _ = await make().send(request: request())
        XCTAssertEqual(http.requests.count, 2)
    }

    private final class Clock: @unchecked Sendable {
        private let lock = NSLock()
        private var date = Date(timeIntervalSince1970: 1_800_000_000)
        var now: Date { lock.withLock { date } }
        func advance(_ seconds: TimeInterval) { lock.withLock { date += seconds } }
    }
}

/// The Mac's runtime management of remote providers against the real Shared engine, with a fake network.
@MainActor
final class RemoteInferenceEngineTests: XCTestCase {
    private let http = FakeRemoteHTTP()
    private let credentials = FakeCredentialStore()

    private struct Run {
        let engine: ObservedEngine
        let runtime: RemoteInferenceRuntime
        let preferences: RemoteInferencePreferences
        let defaults: UserDefaults
        let domain: String
        let directory: URL
        let log: RecordingDiagnostics
    }

    private final class RecordingDiagnostics: DiagnosticSink, @unchecked Sendable {
        private let lock = NSLock()
        private var _lines: [String] = []
        var lines: [String] { lock.withLock { _lines } }
        func log(diagnostic: EngineDiagnostic) { lock.withLock { _lines.append(String(describing: diagnostic)) } }
        func record(event: DiagnosticEvent) { lock.withLock { _lines.append(String(describing: event)) } }
    }

    /// A real engine with the provider chosen (and by default consented) before `start()`, as the app does.
    private func run(consent: Bool = true, choice: RemoteProviderKind? = .openAI, key: String? = secret,
                     inference: Bool = true) async throws -> Run {
        let directory = FakeEngineHost.temporaryDirectory()
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let (defaults, domain) = makeTemporaryDefaults("remote-inference-tests")
        let log = RecordingDiagnostics()
        let engine = try AppConnectors.makeEngineWithUTCFallback(
            config: AppConnectors.makeConfig(dataDirectory: directory, google: nil, microsoft: nil, timeZone: "UTC"),
            host: AppConnectors.makeHost(
                credentials: credentials, authorization: PairFeeds.authorization(), signIn: FakeSignIn(),
                settings: FakeSettingsStorage(EngineSettings(takeover: TakeoverSettings(), inferenceEnabled: inference, systemCalendarEnabled: false)),
                http: PairFeeds(), diagnostics: log, systemCalendar: FakeSystemCalendar()),
            runtimeProviders: true) { _ in }
        addTeardownBlock { engine.shutdown() }
        let preferences = RemoteInferencePreferences(defaults: defaults)
        preferences.choice = choice
        if let choice { preferences.setConsent(consent, for: choice) }
        let keys = RemoteKeyStore(credentials: credentials)
        if let choice, let key { try await keys.set(key, for: choice) }
        let http = http
        let runtime = RemoteInferenceRuntime(preferences: preferences, keys: keys,
                                             limiter: RemoteUsageLimiter(defaults: defaults), http: http.send)
        runtime.attach(to: engine.engine, inferenceEnabled: inference)
        await engine.start()
        for count in 1...2 {
            await engine.send(.addAccount(kindId: "icalsub"))
            let added = await eventually { engine.currentState().accounts.count == count }
            XCTAssertTrue(added, "account \(count)")
        }
        return Run(engine: engine, runtime: runtime, preferences: preferences, defaults: defaults, domain: domain,
                   directory: directory, log: log)
    }

    func testAConsentedProviderIsAskedAndItsAnswerMerges() async throws {
        http.answer(200, #"{"choice":"same"}"#)
        let run = try await run()
        let engine = run.engine
        let merged = await eventually { engine.currentState().events.count == 1 }
        XCTAssertTrue(merged)
        XCTAssertFalse(http.requests.isEmpty)
    }

    func testNothingIsSentWithoutConsentWithoutAChoiceOrWithInferenceOff() async throws {
        http.answer(200, #"{"choice":"same"}"#)
        for (name, consent, choice, inference) in [
            ("no consent", false, RemoteProviderKind.openAI, true),
            ("on this Mac", true, nil, true),
            ("inference off", true, .openAI, false),
        ] as [(String, Bool, RemoteProviderKind?, Bool)] {
            let run = try await run(consent: consent, choice: choice, inference: inference)
            await settle()
            XCTAssertEqual(http.requests.count, 0, name)
            XCTAssertEqual(run.engine.currentState().events.count, 2, name)
            XCTAssertNil(try run.engine.engine.runtimeProviderSnapshot().selection, name)
        }
    }

    func testAnyFailureLeavesTheRulesOnlyResult() async throws {
        for status in [401, 429, 500] {
            http.answer(status, "")
            let before = http.requests.count
            let run = try await run()
            let asked = await eventually { [http] in http.requests.count > before }
            XCTAssertTrue(asked)
            await settle()
            XCTAssertEqual(run.engine.currentState().events.count, 2, "status \(status)")
        }
    }

    func testAnUnsureOrOffSchemaAnswerLeavesTheRulesOnlyResult() async throws {
        for reply in [#"{"choice":"unsure"}"#, #"{"choice":"maybe"}"#, "same"] {
            http.answer(200, reply)
            let before = http.requests.count
            let run = try await run()
            let asked = await eventually { [http] in http.requests.count > before }
            XCTAssertTrue(asked)
            await settle()
            XCTAssertEqual(run.engine.currentState().events.count, 2, reply)
        }
    }

    func testWithdrawingConsentCancelsTheRequestInFlight() async throws {
        http.hang = true
        let run = try await run()
        let asked = await eventually { [http] in !http.requests.isEmpty }
        XCTAssertTrue(asked)
        run.preferences.setConsent(false, for: .openAI)
        run.runtime.apply(inferenceEnabled: true)
        let cancelled = await eventually { [http] in http.cancelled == 1 }
        XCTAssertTrue(cancelled, "the exchange was abandoned, not left to its own timeout")
        XCTAssertEqual(run.engine.currentState().events.count, 2)
    }

    func testTurningTheDuplicateFinderOffClearsTheSelection() async throws {
        let run = try await run()
        run.runtime.apply(inferenceEnabled: false)
        XCTAssertNil(try run.engine.engine.runtimeProviderSnapshot().selection)
        run.runtime.apply(inferenceEnabled: true)
        XCTAssertEqual(try run.engine.engine.runtimeProviderSnapshot().selection?.providerId, "openai")
    }

    func testWithdrawingConsentClearsTheSelection() async throws {
        let run = try await run()
        XCTAssertEqual(try run.engine.engine.runtimeProviderSnapshot().selection?.providerId, "openai")
        run.preferences.setConsent(false, for: .openAI)
        run.runtime.apply(inferenceEnabled: true)
        XCTAssertNil(try run.engine.engine.runtimeProviderSnapshot().selection)
    }

    func testAChangedModelIsUsedByTheNextRegistration() async throws {
        let run = try await run()
        run.preferences.setModel("my-model", for: .openAI)
        run.runtime.apply(inferenceEnabled: true)
        XCTAssertEqual(try run.engine.engine.runtimeProviderSnapshot().selection?.modelId, "my-model")
    }

    func testTestConnectionSaysWhatIsWrong() async throws {
        let run = try await run(inference: false)
        http.answer(200, #"{"choice":"same"}"#)
        var result = await run.runtime.testConnection()
        XCTAssertEqual(result, .succeeded)
        for (status, expected) in [(401, RemoteTestResult.badKey), (429, .rateLimited), (500, .providerError)] {
            http.answer(status, "")
            result = await run.runtime.testConnection()
            XCTAssertEqual(result, expected)
        }
        http.answer(200, "nonsense")
        result = await run.runtime.testConnection()
        XCTAssertEqual(result, .badReply)
        http.result = .failure(URLError(.notConnectedToInternet))
        result = await run.runtime.testConnection()
        XCTAssertEqual(result, .offline)
        run.preferences.setConsent(false, for: .openAI)
        run.runtime.apply(inferenceEnabled: false)
        let sent = http.requests.count
        result = await run.runtime.testConnection()
        XCTAssertEqual(result, .notConsented)
        XCTAssertEqual(http.requests.count, sent)
    }

    /// The key is in the credential store and in the request header, and nowhere else.
    func testTheKeyReachesNoLogSettingsFileOrRequestBody() async throws {
        http.answer(401, "")
        let run = try await run()
        let asked = await eventually { [http] in !http.requests.isEmpty }
        XCTAssertTrue(asked)
        _ = await run.runtime.testConnection()
        await settle()
        XCTAssertEqual(http.requests.first?.value(forHTTPHeaderField: "Authorization"), "Bearer \(secret)",
                       "the control: the key really was in play")
        for request in http.requests {
            XCTAssertFalse(String(decoding: request.httpBody ?? Data(), as: UTF8.self).contains(secret))
        }
        XCTAssertFalse(run.log.lines.joined().contains(secret), "diagnostics")
        let stored = run.defaults.persistentDomain(forName: run.domain) ?? [:]
        XCTAssertFalse(stored.isEmpty, "the control: settings were written")
        XCTAssertFalse(String(describing: stored).contains(secret), "settings")
        let files = FileManager.default.enumerator(at: run.directory, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []
        XCTAssertFalse(files.isEmpty, "the control: the engine wrote files")
        for file in files {
            guard let data = try? Data(contentsOf: file) else { continue }
            XCTAssertNil(data.range(of: Data(secret.utf8)), file.lastPathComponent)
        }
    }
}

@MainActor
final class InferenceSwitchingTests: XCTestCase {
    /// Records what reaches the engine, so the order between the two runtimes is visible.
    private final class Recorder: RuntimeProviderControlling, RemoteProviderControlling {
        var selection: String?
        var transports: [RemoteTransport] = []
        func registerRuntimeProvider(provider: RuntimeProviderRegistration, callback: LocalDecisionProvider) throws {}
        func updateRuntimeModelAvailability(providerId: String, modelId: String, available: Bool) throws {}
        func registerRemoteProvider(provider: RemoteProviderRegistration, transport: RemoteTransport) throws {
            transports.append(transport)
        }
        func setRemoteProviderConsent(providerId: String, granted: Bool) throws {}
        func testRemoteProvider(providerId: String) async throws -> RemoteTestOutcome { .succeeded }
        func removeRuntimeProvider(providerId: String) throws -> RuntimeProviderChange { throw HostError.Denied }
        func selectRuntimeModel(providerId: String, modelId: String) throws { selection = providerId }
        func clearRuntimeSelection() throws { selection = nil }
        func runtimeProviderSnapshot() throws -> RuntimeProviderSnapshot { throw HostError.Denied }
    }

    /// A new provider, model or consent makes a new transport; the per-minute ceiling is the app's, not the transport's.
    func testTheRateLimitSurvivesAChangeOfModelProviderOrConsent() async throws {
        let engine = Recorder()
        let (defaults, _) = makeTemporaryDefaults("remote-inference-tests")
        let preferences = RemoteInferencePreferences(defaults: defaults)
        let keys = RemoteKeyStore(credentials: FakeCredentialStore())
        try await keys.set(secret, for: .openAI)
        try await keys.set(secret, for: .jev)
        let http = FakeRemoteHTTP()
        let remote = RemoteInferenceRuntime(preferences: preferences, keys: keys,
                                            limiter: RemoteUsageLimiter(defaults: defaults, perMinute: 1), http: http.send)
        preferences.choice = .openAI
        preferences.setConsent(true, for: .openAI)
        preferences.setConsent(true, for: .jev)
        remote.attach(to: engine, inferenceEnabled: true)
        preferences.setModel("another", for: .openAI)
        remote.apply(inferenceEnabled: true)
        preferences.choice = .jev
        remote.apply(inferenceEnabled: true)
        preferences.setConsent(false, for: .jev)
        remote.apply(inferenceEnabled: true)
        preferences.setConsent(true, for: .jev)
        remote.apply(inferenceEnabled: true)

        XCTAssertEqual(engine.transports.count, 4)
        for (index, transport) in engine.transports.enumerated() {
            let kind: RemoteProviderKind = index < 2 ? .openAI : .jev
            _ = await transport.send(request: RemoteRequest(url: kind.endpoint, headers: [:], body: Data()))
        }
        XCTAssertEqual(http.requests.count, 1)
    }

    private final class Model: LocalDecisionModel, @unchecked Sendable {
        var isAvailable: Bool { true }
        func generate(instructions: String, prompt: String, choiceIDs: [String]) async throws -> String { "unsure" }
    }

    private final class Silent: LocalDecisionProvider, @unchecked Sendable {
        func decide(request: LocalDecisionRequest) async -> String? { nil }
    }

    func testOnlyTheChosenFinderIsEverSelected() throws {
        let engine = Recorder()
        let (defaults, _) = makeTemporaryDefaults("remote-inference-tests")
        let preferences = RemoteInferencePreferences(defaults: defaults)
        let keys = RemoteKeyStore(credentials: FakeCredentialStore())
        let remote = RemoteInferenceRuntime(preferences: preferences, keys: keys,
                                            limiter: RemoteUsageLimiter(defaults: defaults), http: FakeRemoteHTTP().send)
        let apple = AppleLocalRuntime(runtime: AppleRuntimeProvider(model: Model(), provider: Silent()))
        apple.attach(to: engine, optedIn: false)
        remote.attach(to: engine, inferenceEnabled: false)

        InferenceSelection.apply(enabled: true, apple: apple, remote: remote)
        XCTAssertEqual(engine.selection, "apple-intelligence", "on this Mac is the default")

        preferences.choice = .anthropic
        InferenceSelection.apply(enabled: true, apple: apple, remote: remote)
        XCTAssertNil(engine.selection, "choosing a service without consent is rules only, not a quiet fallback")
        apple.recheck()
        XCTAssertNil(engine.selection)

        preferences.setConsent(true, for: .anthropic)
        InferenceSelection.apply(enabled: true, apple: apple, remote: remote)
        XCTAssertEqual(engine.selection, "anthropic")

        preferences.choice = nil
        InferenceSelection.apply(enabled: true, apple: apple, remote: remote)
        XCTAssertEqual(engine.selection, "apple-intelligence")
    }
}

/// Two feeds with one look-alike event each, so only a model can merge them.
private final class PairFeeds: HttpTransport, @unchecked Sendable {
    // Already under way: the engine fetches only to just past midnight UTC, so a later start can fall outside it.
    private let start = Date().addingTimeInterval(-60)

    static func authorization() -> FakeAuthorization {
        let links = LinkBox()
        return FakeAuthorization(prompt: { _ in ["link": links.next()] })
    }

    func send(request: HttpRequest) async throws -> HttpResponse {
        let id = request.url.lastPathComponent
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        let text = [
            "BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//test//EN", "BEGIN:VEVENT", "UID:\(id)@example.invalid",
            "DTSTAMP:20261114T100000Z", "DTSTART:\(formatter.string(from: start))",
            "DTEND:\(formatter.string(from: start.addingTimeInterval(1800)))",
            "SUMMARY:\(id == "2.ics" ? "Team sync" : "Standup")", "END:VEVENT", "END:VCALENDAR",
        ].joined(separator: "\r\n") + "\r\n"
        return HttpResponse(status: 200, headers: ["content-type": "text/calendar"], body: Data(text.utf8))
    }
}

final class RemoteInferenceTextTests: XCTestCase {
    func testTheExplanationSaysWhatLeavesAndWhoReceivesIt() {
        for kind in RemoteProviderKind.allCases {
            let text = RemoteInferenceText.explanation(kind)
            XCTAssertTrue(text.contains(kind.displayName) && text.contains("titles") && text.contains("No notes, attendees"), text)
        }
    }

    func testEveryFailureHasItsOwnWords() {
        let results: [RemoteTestResult] = [.succeeded, .notConsented, .noKey, .badKey, .rateLimited, .dailyLimit,
                                           .offline, .timedOut, .badReply, .providerError]
        let messages = results.map { RemoteInferenceText.message($0, kind: .openAI) }
        XCTAssertEqual(Set(messages).count, results.count)
    }
}
