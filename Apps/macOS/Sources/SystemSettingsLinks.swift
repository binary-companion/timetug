import AppKit

/// System Settings pages that the app opens.
enum SystemSettingsLinks {
    private static let calendarPrivacy = "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars"

    /// Opens the Calendars privacy page, where Apple Calendar access is granted.
    static func openCalendarPrivacy() {
        if let url = URL(string: calendarPrivacy) { NSWorkspace.shared.open(url) }
    }
}
