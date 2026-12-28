import Foundation
import OSLog
import TimeTugKit
import WidgetKit

/// Writes the engine's agenda snapshot for widgets and reloads their timelines only when the events changed.
@MainActor
final class WidgetSnapshotPublisher {
    private static let log = Logger(subsystem: "com.timetug.app", category: "widgets")

    private let store: WidgetSnapshotStore
    private var lastEvents: [TimeTugKit.WidgetEvent]?
    private var reloadTask: Task<Void, Never>?

    init(store: WidgetSnapshotStore = WidgetSnapshotStore()) {
        self.store = store
    }

    func publish(_ snapshot: TimeTugKit.WidgetSnapshot) {
        do {
            try store.write(snapshot)
        } catch {
            Self.log.error("widget snapshot not written: \(error.localizedDescription, privacy: .public)")
            return
        }
        if #available(macOS 26.0, *) { ControlCenter.shared.reloadAllControls() }
        guard snapshot.events != lastEvents else { return }
        lastEvents = snapshot.events
        reloadTask?.cancel()
        reloadTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            WidgetCenter.shared.reloadAllTimelines()
        }
    }
}
