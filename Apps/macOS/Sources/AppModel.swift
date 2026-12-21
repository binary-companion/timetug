import AppleIntelligenceInference
import TimeTugKit
import Foundation

/// Observable state the SwiftUI views render.
@MainActor
final class AppModel: ObservableObject {
    @Published var agenda: DayAgenda = .empty
    @Published var calendars: [CalendarInfo] = []
    /// A quiet hint that a second copy of TimeTug was opened (see `CollisionNotice`).
    @Published var collisionNotice: CollisionNotice?
    @Published var statuses: [String: SourceStatus] = [:]
    /// Quiet per-source hints from the latest snapshot, keyed like `statuses`.
    @Published var notices: [String: [SourceNotice]] = [:]
    @Published var sourceNames: [String: String] = [:]
    /// Takeover lead time, shown in the popup footer.
    @Published var leadTime: TimeInterval = 60
    /// State of the optional on-device duplicate finder, for the Calendars pane.
    @Published var inferenceStatus: InferenceStatus = .disabled
    /// Why the on-device model is or is not usable on this Mac, read when the engine was built. A Mac without the
    /// model API at all can never run it.
    @Published var localModelAvailability: LocalModelAvailability = .unsupported
    /// Look-alike events kept separate (event id -> others), for the popup's manual "Merge".
    @Published var candidates: [String: [TimeTugCalendarEvent]] = [:]
    /// How the popup cards are drawn; mirrors the setting.
    @Published var popupCardStyle: PopupCardStyle = .defaultStyle
    /// Whether the engine's initial load finished (`start()` returned). Until then `agenda` is a placeholder or a
    /// partial publish, not a loaded day, so the menu bar shows the icon alone instead of claiming "No Meetings".
    @Published var hasCompletedInitialLoad = false
}
