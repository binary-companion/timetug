import Foundation
import SwiftUI

extension AgendaEntry {
    /// The snapshot when there is one and it is not stale at the entry's date.
    var freshSnapshot: WidgetSnapshot? {
        guard let snapshot, !snapshot.isStale(now: date) else { return nil }
        return snapshot
    }
}

extension WidgetEvent {
    /// The event's join link when `JoinURLPolicy` allows it.
    var allowedJoinURL: URL? {
        guard let joinURL, JoinURLPolicy.isAllowed(joinURL) else { return nil }
        return joinURL
    }
}

struct OpenAppPlaceholder: View {
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "calendar.badge.clock").font(.title2)
            Text("Open TimeTug to load your meetings")
                .font(.caption).multilineTextAlignment(.center)
        }
        .foregroundStyle(.secondary)
    }
}
