import TimeTugKit
import XCTest
@testable import TimeTug

/// #202: the menu bar title must not claim "No Meetings" from the placeholder before the engine's initial load.
///
/// The only trustworthy signal is the engine's own completion: `start()` returns when the first refresh has been
/// applied (`timetug-shared`, engine `start` → `apply_sources` → `refresh(None)` → `apply` → `publish`). A state
/// arriving — even with a revision above 0 — is not proof: settings and account writes publish too, before the agenda
/// is loaded. So `AppCoordinator` flips `AppModel.hasCompletedInitialLoad` after `await engine.start()` returns, and
/// until then next-meeting mode shows the icon alone. A genuine empty day still says "No Meetings".
///
/// The engine itself is untouched: a source that failed during the initial load still lets `start()` settle
/// (Ok/NeedsPermission/AuthExpired/Failing are all recorded results), and no sources at all is a settled empty day.
@MainActor
final class InitialLoadMenuBarTitleTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func event(startingIn seconds: TimeInterval, title: String = "Standup") -> TimeTugCalendarEvent {
        var event = TimeTugCalendarEvent(
            event: CalendarEvent(
                eventID: "e1", calendarID: "work", title: title,
                start: now.addingTimeInterval(seconds), end: now.addingTimeInterval(seconds + 1800)),
            sourceID: "eventkit")
        event.otherAttendeeCount = 1
        return event
    }

    private func state(
        revision: UInt64, events: [TimeTugCalendarEvent] = [], status: SourceStatus? = nil
    ) -> EngineState {
        var state = EngineState.empty
        state.revision = revision
        state.events = events
        if let status { state.statuses = ["eventkit": status] }
        state.settings.takeover.takeoverCalendarKeys = Set(events.map(\.calendarKey))
        state.settings.takeover.leadTime = 120
        state.agenda = DayAgenda.make(
            events: events, settings: state.settings.takeover, now: now, calendar: .current)
        state.nextPendingStart = events.map(\.start).min()
        return state
    }

    // MARK: - (a) Before the initial load completes the title is nil, whatever was published

    func testBeforeTheInitialLoadCompletesNextMeetingModeShowsTheIconAlone() {
        let model = AppModel()
        XCTAssertFalse(model.hasCompletedInitialLoad, "the model starts without the initial load")

        // The placeholder the coordinator draws from before the engine publishes anything.
        XCTAssertNil(EngineModelMirror.statusTitle(
            .empty, mode: .nextMeeting, now: now, initialLoadCompleted: false))
        // An early nonzero state (settings/accounts) without the loaded agenda is not a loaded day either.
        XCTAssertNil(EngineModelMirror.statusTitle(
            state(revision: 1, status: .ok), mode: .nextMeeting, now: now, initialLoadCompleted: false))
        XCTAssertNil(EngineModelMirror.statusTitle(
            state(revision: 1), mode: .nextMeeting, now: now, initialLoadCompleted: false))
        // The other modes keep their own behaviour.
        XCTAssertNil(EngineModelMirror.statusTitle(
            .empty, mode: .iconOnly, now: now, initialLoadCompleted: false))
        XCTAssertNil(EngineModelMirror.statusTitle(
            .empty, mode: .countdown, now: now, initialLoadCompleted: false))
    }

    // MARK: - (b) A genuine empty day after the load says "No Meetings"

    func testAGenuineEmptyDayAfterTheLoadStillSaysNoMeetings() {
        XCTAssertEqual(
            EngineModelMirror.statusTitle(
                state(revision: 2, status: .ok), mode: .nextMeeting, now: now,
                initialLoadCompleted: true),
            "No Meetings")
    }

    // MARK: - (c) Once the load completed, a normal day shows its normal title

    func testAfterTheLoadCompletesANormalDayShowsItsTitle() {
        let soon = state(revision: 2, events: [event(startingIn: 300, title: "Standup")], status: .ok)
        XCTAssertEqual(
            EngineModelMirror.statusTitle(
                soon, mode: .nextMeeting, now: now, initialLoadCompleted: true),
            "Standup · 5m")
        XCTAssertEqual(
            EngineModelMirror.statusTitle(
                soon, mode: .countdown, now: now, initialLoadCompleted: true), "5m")
    }

    // MARK: - (d) A failed source still settles the initial load; the empty day shows, not a blank menu bar

    func testAFailingSourceStillSettlesTheInitialLoadAndShowsTheEmptyDay() {
        XCTAssertEqual(
            EngineModelMirror.statusTitle(
                state(revision: 2, status: .failing("offline")), mode: .nextMeeting, now: now,
                initialLoadCompleted: true),
            "No Meetings",
            "a source that failed during the initial load is a settled empty day, not a blank menu bar")
    }

    // MARK: - Coordinator wiring

    /// `AppCoordinator.start()` cannot be driven in the unit-test host (it creates a real status item, a global
    /// shortcut, timers and the app group; `AppDelegate` guards them off for tests), so the ordering it performs is
    /// pinned through the same static helper it calls, with a fake engine.
    func testTheSettledStateIsAppliedBeforeTheFlagFlipsAndTheRedrawUsesIt() async {
        let partial = state(revision: 1, status: .ok)   // settings/accounts publish, agenda not loaded
        let settled = state(revision: 2, events: [event(startingIn: 300)], status: .ok)
        let engine = InitialLoadEngine(publishes: [partial], current: settled)
        await engine.start()
        XCTAssertTrue(engine.started, "the fake publishes its partial states while start() runs")

        let model = AppModel()
        var rendered: [EngineState] = []
        AppCoordinator.settleInitialLoad(model: model, engine: engine) { rendered.append($0) }

        XCTAssertEqual(rendered.last, settled, "the settled state is applied, not the partial one still in the stream")
        XCTAssertTrue(model.hasCompletedInitialLoad, "the flag flips only after start() returned")
        XCTAssertEqual(
            EngineModelMirror.statusTitle(
                rendered.last ?? .empty, mode: .nextMeeting, now: now,
                initialLoadCompleted: model.hasCompletedInitialLoad),
            "Standup · 5m",
            "the redraw after the flag flips uses the settled state, not the stale partial one")
    }

    /// A failing source and no source at all both end in the same place: the flick of the flag, and the empty day.
    func testTheSettledEmptyAndFailedDaysShowNoMeetingsAfterStartReturns() async {
        for settled in [
            state(revision: 2, status: .failing("offline")),
            state(revision: 2),   // no sources configured
        ] {
            let engine = InitialLoadEngine(publishes: [state(revision: 1, status: .ok)], current: settled)
            await engine.start()
            let model = AppModel()
            var last: EngineState = .empty
            AppCoordinator.settleInitialLoad(model: model, engine: engine) { last = $0 }
            XCTAssertTrue(model.hasCompletedInitialLoad)
            XCTAssertEqual(
                EngineModelMirror.statusTitle(
                    last, mode: .nextMeeting, now: now, initialLoadCompleted: model.hasCompletedInitialLoad),
                "No Meetings")
        }
    }
}

/// An engine whose stream carries only the states published *before* the initial load settled (the partial ones) and
/// whose `currentState()` holds the settled state, as `ObservedEngine` promises: `start()` returns once the first
/// refresh was applied, while the state stream can still be delivering an earlier partial state.
private final class InitialLoadEngine: EngineHosting, @unchecked Sendable {
    private let publishes: [EngineState]
    private let settledState: EngineState
    private let lock = NSLock()
    private var didStart = false

    init(publishes: [EngineState], current: EngineState) {
        self.publishes = publishes
        self.settledState = current
    }

    var started: Bool { lock.withLock { didStart } }

    var states: AsyncStream<EngineState> {
        let publishes = publishes
        return AsyncStream { continuation in
            for state in publishes { continuation.yield(state) }
            continuation.finish()
        }
    }

    var events: AsyncStream<EngineEvent> { AsyncStream { $0.finish() } }

    /// Returns only when the engine's initial load settled, as the real engine's does.
    func start() async { lock.withLock { didStart = true } }

    func send(_ command: EngineCommand) async {}
    func applySettings(_ change: (inout EngineSettings) -> Void) async {}
    func currentState() -> EngineState { settledState }
    func setTimeZone(_ identifier: String) throws {}
}
