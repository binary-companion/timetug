import AppKit
import SwiftUI
import TimeTugKit

/// The left-click popup: problems, header, today's cards, lead-time footer. Sizes to its content.
struct DropdownView: View {
    @ObservedObject var model: AppModel
    let onOpenSettings: () -> Void
    let onJoin: (URL) -> Void
    let onUnmerge: (TimeTugCalendarEvent) -> Void
    let onSeparate: (TimeTugCalendarEvent, [MergedMember]) -> Void
    let onMerge: (TimeTugCalendarEvent, TimeTugCalendarEvent) -> Void
    let onDismissCollision: () -> Void

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var listHeight: CGFloat = 0
    @State private var chromeHeight: CGFloat = 0

    private var palette: PopupPalette { PopupPalette(scheme) }

    private var cardStyle: PopupCardStyle {
        if reduceTransparency || contrast == .increased { return .solid }
        return PopupCardStyle.available.contains(model.popupCardStyle) ? model.popupCardStyle : PopupCardStyle.defaultStyle
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            content(now: context.date)
        }
        .frame(width: PopupStyle.width)
        .background {
            if PopupStyle.usesSolidBackground { palette.surface.ignoresSafeArea() }
        }
    }

    private func content(now: Date) -> some View {
        let rows = PopupRowModel.rows(agenda: model.agenda, calendars: model.calendars, now: now)
        let left = PopupRowModel.meetingsLeft(agenda: model.agenda)
        let totalTimed = model.agenda.items.filter { !$0.event.isAllDay }.count
        let listMax = max(120, PopupStyle.maxHeight - chromeHeight)

        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                if let notice = model.collisionNotice {
                    CollisionNoticeRow(notice: notice, onDismiss: onDismissCollision)
                        .padding(.horizontal, 12).padding(.top, 12)
                }
                if !problems.isEmpty {
                    VStack(spacing: 6) {
                        ForEach(problems, id: \.sourceID) {
                            ProblemRow(message: $0.message, showsPrivacyLink: $0.status == .needsPermission)
                        }
                    }
                    .padding(.horizontal, 12).padding(.top, 12)
                }
                header(now: now, meetingsLeft: left, totalTimed: totalTimed)
            }
            .measureHeight { chrome in chromeHeight = chrome + footerHeight }

            if rows.isEmpty {
                EmptyState()
            } else {
                if left == 0 { NoMoreMeetings() }
                ScrollView {
                    CardGroup(style: cardStyle) {
                        VStack(spacing: 8) {
                            ForEach(Array(zip(rows, model.agenda.items)), id: \.0.id) { row, item in
                                EventCard(row: row, event: item.event, now: now,
                                          calendarTitle: calendarTitle(for: item.event),
                                          palette: palette, style: cardStyle,
                                          strongBorder: contrast == .increased,
                                          candidates: model.candidates[item.event.id] ?? [],
                                          onUnmerge: onUnmerge, onSeparate: onSeparate, onMerge: onMerge, onJoin: onJoin)
                            }
                        }
                    }
                    .animation(reduceMotion ? nil : .snappy, value: rows)
                    .padding(.horizontal, 12).padding(.vertical, 4)
                    .measureHeight { listHeight = $0 }
                }
                .scrollIndicators(.automatic)
                .frame(height: min(listHeight, listMax))
            }

            Text(PopupText.tugFooter(leadTime: model.leadTime))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .frame(height: 16)
                .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 12)
        }
    }

    /// Footer text height (16) plus its vertical padding (8 + 12).
    private var footerHeight: CGFloat { 36 }

    private func header(now: Date, meetingsLeft: Int, totalTimed: Int) -> some View {
        HStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 30, height: 30)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(PopupText.weekday(now: now)).font(.system(size: 15, weight: .medium))
                Text(PopupText.summary(now: now, meetingsLeft: meetingsLeft, totalTimed: totalTimed))
                    .font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            GearButton(action: onOpenSettings)
        }
        .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 8)
    }

    private func calendarTitle(for event: TimeTugCalendarEvent) -> String? {
        model.calendars.first { $0.key == event.calendarKey }?.title
    }

    private struct Problem { let sourceID: String; let status: SourceStatus; let message: String }

    private var problems: [Problem] {
        model.statuses.compactMap { sourceID, status in
            let name = model.sourceNames[sourceID] ?? sourceID
            switch status {
            case .ok: return nil
            case .needsPermission: return Problem(sourceID: sourceID, status: status, message: "\(name) access denied")
            case .authExpired: return Problem(sourceID: sourceID, status: status, message: "\(name) needs you to sign in again")
            case .failing(let reason): return Problem(sourceID: sourceID, status: status, message: "\(name) failed: \(reason)")
            @unknown default: return Problem(sourceID: sourceID, status: status, message: "\(name) failed")
            }
        }
        .sorted { $0.sourceID < $1.sourceID }
    }
}

// MARK: - Height measuring

private struct HeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

private extension View {
    /// Reports the view's laid-out height.
    func measureHeight(_ onChange: @escaping (CGFloat) -> Void) -> some View {
        background(GeometryReader { Color.clear.preference(key: HeightKey.self, value: $0.size.height) })
            .onPreferenceChange(HeightKey.self) { h in
                DispatchQueue.main.async { onChange(h) }
            }
    }
}

// MARK: - Pieces

private struct ProblemRow: View {
    let message: String
    let showsPrivacyLink: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).accessibilityHidden(true)
            Text(message).font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if showsPrivacyLink {
                Button("Open System Settings") {
                    SystemSettingsLinks.openCalendarPrivacy()
                }
                .buttonStyle(.link)
                .font(.system(size: 12))
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(Color.orange.opacity(0.16), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

private struct EmptyState: View {
    var body: some View {
        VStack(spacing: 6) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable().frame(width: 72, height: 72)
                .accessibilityHidden(true)
            Text("No meetings today").font(.system(size: 16, weight: .medium))
            Text("Enjoy the quiet.").font(.system(size: 13)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22)
        .accessibilityElement(children: .combine)
    }
}

private struct NoMoreMeetings: View {
    var body: some View {
        HStack(spacing: 6) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable().frame(width: 16, height: 16).accessibilityHidden(true)
            Text("No more meetings today. Nice.").font(.system(size: 12)).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16).padding(.bottom, 8)
    }
}

/// Header gear: a glass button on macOS 26+ (it sits on the popover, not inside a card), a tinted fill before.
private struct GearButton: View {
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        if #available(macOS 26.0, *) {
            Button(action: action) {
                Image(systemName: "gearshape").font(.system(size: 13)).frame(width: 28, height: 28)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .accessibilityLabel("Settings")
        } else {
            Button(action: action) {
                Image(systemName: "gearshape")
                    .font(.system(size: 13))
                    .frame(width: 28, height: 28)
                    .background(Color.secondary.opacity(hovering ? 0.26 : 0.16), in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            .accessibilityLabel("Settings")
        }
    }
}
