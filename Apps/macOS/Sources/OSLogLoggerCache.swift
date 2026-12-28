import Foundation
import os

/// One cache of `Logger`s per category for a subsystem, shared by the app's OSLog writers.
final class OSLogLoggerCache: @unchecked Sendable {
    /// The app's one cache. `OSLogDiagnosticLog` and `OSLogEngineDiagnostics` map levels differently, but write
    /// under the same subsystem and categories, so they share these loggers.
    static let app = OSLogLoggerCache(subsystem: "com.timetug.app")

    private let subsystem: String
    private let lock = NSLock()
    private var loggers: [String: Logger] = [:]

    init(subsystem: String) {
        self.subsystem = subsystem
    }

    func logger(for category: String) -> Logger {
        lock.withLock {
            if let existing = loggers[category] { return existing }
            let created = Logger(subsystem: subsystem, category: category)
            loggers[category] = created
            return created
        }
    }
}
