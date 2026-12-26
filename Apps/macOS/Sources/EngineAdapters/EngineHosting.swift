import Foundation
import TimeTugKit

/// What the coordinator needs from the engine. `ObservedEngine` is the real one; tests substitute a fake to check
/// what the coordinator sends and in which order.
protocol EngineHosting: AnyObject, Sendable {
    var states: AsyncStream<EngineState> { get }
    var events: AsyncStream<EngineEvent> { get }
    func start() async
    func send(_ command: EngineCommand) async
    /// `applySettings { $0.takeover.leadTime = 120 }` against the engine's latest settings.
    func applySettings(_ change: (inout EngineSettings) -> Void) async
    func currentState() -> EngineState
    /// Tells the engine the system time zone changed; follow with `.system(.timeZoneChanged)`.
    func setTimeZone(_ identifier: String) throws
    /// The runtime provider interface, when this engine was built with one (nil for a fake and for a Mac that cannot
    /// run the on-device model).
    var runtimeProviders: (any RuntimeProviderControlling)? { get }
    /// The same engine's remote provider interface; nil exactly when `runtimeProviders` is unusable or for a fake.
    var remoteProviders: (any RemoteProviderControlling)? { get }
}

extension EngineHosting {
    var runtimeProviders: (any RuntimeProviderControlling)? { nil }
    var remoteProviders: (any RemoteProviderControlling)? { nil }
}

extension ObservedEngine: EngineHosting {
    var runtimeProviders: (any RuntimeProviderControlling)? { engine }
    var remoteProviders: (any RemoteProviderControlling)? { engine }
}

extension EngineHosting {
    /// The first state the engine publishes (revision above 0), which carries the settings and accounts loaded from
    /// storage. `start()` can return before it arrives; until then `currentState()` is the empty placeholder.
    func firstPublishedState() async -> EngineState {
        for await state in states where state.revision > 0 { return state }
        return currentState()   // the stream ended (shut down) before a state was published
    }
}

extension EngineState {
    /// The state before the engine's first publication (revision 0): nothing known about this Mac yet.
    static let empty = EngineState(
        revision: 0, agenda: .empty, events: [], calendars: [], statuses: [:], notices: [:],
        sourceNames: [:], candidates: [:], accounts: [], accountStatus: .empty,
        settings: EngineSettings(takeover: TakeoverSettings(), inferenceEnabled: false, systemCalendarEnabled: true),
        inferenceStatus: .noEngine, ledger: TakeoverLedger(keyCount: 0), nextTakeover: nil, takeoverVisible: false,
        nextPendingStart: nil, availableAccountKinds: [])
}

extension AccountStatus {
    static let empty = AccountStatus(
        accounts: [], isWorking: false, buildFailures: [:], errorMessage: nil, waitingStyle: .browser)
}

extension DayAgenda {
    /// No events today.
    static let empty = DayAgenda(items: [], next: nil)
}
