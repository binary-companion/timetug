import Foundation
import TimeTugKit

/// Visible label strings, shared by the views and the search catalog so they cannot drift.
/// `appearance` is a deliberate exception: it labels the search result, not the section it reveals
/// (that section is named more specifically to avoid redundant naming).
enum SettingsText {
    static let accounts = "Accounts"
    static let diagnostics = "Diagnostics"
    static let appleCalendar = "Apple Calendar"
    static let enableTug = "Enable Tug"
    static let leadTime = "Lead time"
    static let videoLink = "Require a video link"
    static let requireAttendees = "Require other attendees"
    static let testTug = "Test tug"
    static let skipAllDay = "Skip all-day events"
    static let dedupInference = "Find duplicates with on-device intelligence"
    static let appearance = "Appearance"
    static let popupCards = "Popup Cards"
    static let menuBarText = "Menu Bar Text"
    static let launchAtLogin = "Launch at login"
    static let tugCheckbox = "Tug"
    static let checkForUpdates = "Check for Updates"
    static let automaticUpdates = "Automatic updates"
    static let betaUpdates = "Beta updates"
    static let popupShortcut = "Show today's meetings"
}

/// Search and highlight anchors for settings controls and rows. One list, so a view's highlight and its search entry
/// cannot drift apart.
enum SettingsAnchor: String {
    case accounts
    case diagnostics
    case softwareUpdate = "software-update"
    case automaticUpdates = "automatic-updates"
    case betaUpdates = "beta-updates"
    case enableTug = "enable-tug"
    case leadTime = "lead-time"
    case videoLink = "video-link"
    case requireAttendees = "require-attendees"
    case testTakeover = "test-takeover"
    case skipAllDay = "skip-all-day"
    case dedupInference = "dedup-inference"
    case appearance
    case popupCardStyle = "popup-card-style"
    case menuBarText = "menu-bar-text"
    case launchAtLogin = "launch-at-login"
    case popupShortcut = "popup-shortcut"

    /// The Software Update entries; builds without an in-app updater do not offer them.
    static let updateIDs: Set<String> = Set(
        [SettingsAnchor.softwareUpdate, .automaticUpdates, .betaUpdates].map(\.rawValue))
}

struct SettingsSearchItem: Hashable, Identifiable {
    let id: String
    let title: String
    let keywords: [String]
    let pane: SettingsPane
}

enum SettingsSearch {
    static let calendarIDPrefix = "calendar:"

    static let catalog: [SettingsSearchItem] = [
        .init(id: SettingsAnchor.accounts.rawValue, title: SettingsText.accounts,
              keywords: ["google", "microsoft", "outlook", "office 365", "exchange", "account", "accounts", "sign in", "add account", "remove account", "apple calendar", "eventkit", "icloud", "caldav", "fastmail", "nextcloud", "ical", "ics", "webcal", "feed", "subscription", "meetup", "connect"], pane: .accounts),
        .init(id: SettingsAnchor.diagnostics.rawValue, title: SettingsText.diagnostics,
              keywords: ["log", "logs", "support", "debug", "copy diagnostics", "troubleshoot", "problem", "report"], pane: .accounts),
        .init(id: SettingsAnchor.softwareUpdate.rawValue, title: SettingsText.checkForUpdates,
              keywords: ["update", "updates", "upgrade", "version", "software update", "sparkle"], pane: .general),
        .init(id: SettingsAnchor.automaticUpdates.rawValue, title: SettingsText.automaticUpdates,
              keywords: ["update", "updates", "automatic", "download", "install", "software update"], pane: .general),
        .init(id: SettingsAnchor.betaUpdates.rawValue, title: SettingsText.betaUpdates,
              keywords: ["update", "updates", "beta", "prerelease", "pre-release", "preview", "early access", "software update"], pane: .general),
        .init(id: SettingsAnchor.enableTug.rawValue, title: SettingsText.enableTug,
              keywords: ["disable", "pause", "off", "mute", "stop", "do not disturb", "focus", "takeover", "take over", "tug"], pane: .tugRules),
        .init(id: SettingsAnchor.leadTime.rawValue, title: SettingsText.leadTime,
              keywords: ["tug", "takeover", "take over", "before", "start", "minutes", "at start", "warning"], pane: .tugRules),
        .init(id: SettingsAnchor.videoLink.rawValue, title: SettingsText.videoLink,
              keywords: ["tug", "takeover", "take over", "zoom", "meet", "teams", "conference", "only events", "only events with a video link", "video link required"], pane: .tugRules),
        .init(id: SettingsAnchor.requireAttendees.rawValue, title: SettingsText.requireAttendees,
              keywords: ["tug", "takeover", "take over", "solo", "alone", "attendees", "guests", "skip", "only events"], pane: .tugRules),
        .init(id: SettingsAnchor.testTakeover.rawValue, title: SettingsText.testTug,
              keywords: ["tug", "takeover", "take over", "preview", "overlay", "try"], pane: .tugRules),
        .init(id: SettingsAnchor.skipAllDay.rawValue, title: SettingsText.skipAllDay,
              keywords: ["list", "hide", "all day", "takeover", "take over", "tug"], pane: .calendars),
        .init(id: SettingsAnchor.dedupInference.rawValue, title: SettingsText.dedupInference,
              keywords: ["duplicate", "duplicates", "merge", "merged", "same meeting", "ai", "apple intelligence", "on-device", "beta", "inference", "openai", "anthropic", "jev", "typesafe", "api key"], pane: .ai),
        .init(id: SettingsAnchor.appearance.rawValue, title: SettingsText.appearance,
              keywords: ["theme", "light", "dark", "auto", "automatic", "mode", "dark mode", "color scheme"], pane: .appearance),
        .init(id: SettingsAnchor.popupCardStyle.rawValue, title: SettingsText.popupCards,
              keywords: ["glass", "frosted", "translucent", "solid", "bubbles", "cards", "style", "popup"], pane: .appearance),
        .init(id: SettingsAnchor.menuBarText.rawValue, title: SettingsText.menuBarText,
              keywords: ["menu bar", "text", "next meeting", "countdown", "title", "next to the icon"], pane: .appearance),
        .init(id: SettingsAnchor.launchAtLogin.rawValue, title: SettingsText.launchAtLogin,
              keywords: ["startup", "open at login", "boot"], pane: .general),
        .init(id: SettingsAnchor.popupShortcut.rawValue, title: SettingsText.popupShortcut,
              keywords: ["hotkey", "shortcut", "keyboard", "global", "popup", "open", "toggle"], pane: .general),
    ]

    static func entries(includingUpdates: Bool) -> [SettingsSearchItem] {
        includingUpdates ? catalog : catalog.filter { !SettingsAnchor.updateIDs.contains($0.id) }
    }

    static func results(for query: String, calendars: [CalendarInfo]) -> [SettingsSearchItem] {
        let needle = fold(query.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !needle.isEmpty else { return [] }

        let calendarItems = calendars.map {
            SettingsSearchItem(id: calendarIDPrefix + $0.key, title: $0.title, keywords: [$0.accountName].compactMap { $0 }, pane: .calendars)
        }
        let all = entries(includingUpdates: Distribution.current.supportsInAppUpdates) + calendarItems
        let titleMatches = all.filter { fold($0.title).contains(needle) }
        let keywordMatches = all.filter { item in
            !fold(item.title).contains(needle) && item.keywords.contains { fold($0).contains(needle) }
        }
        return titleMatches + keywordMatches
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }
}
