import SwiftUI
import TimeTugKit

/// One meeting card in the popup: time, title, status pills, progress, merged members and actions.
struct EventCard: View {
    let row: PopupRowModel
    let event: TimeTugCalendarEvent
    let now: Date
    let calendarTitle: String?
    let palette: PopupPalette
    let style: PopupCardStyle
    let strongBorder: Bool
    let candidates: [TimeTugCalendarEvent]
    let onUnmerge: (TimeTugCalendarEvent) -> Void
    let onSeparate: (TimeTugCalendarEvent, [MergedMember]) -> Void
    let onMerge: (TimeTugCalendarEvent, TimeTugCalendarEvent) -> Void
    let onJoin: (URL) -> Void

    @State private var isExpanded = false

    private var isPast: Bool { row.kind == .past }
    private var isNext: Bool { row.kind == .next }
    /// Fixed brand text colors only on the opaque style; glass and material use semantic colors.
    private var titleColor: Color {
        style == .solid ? (isPast ? palette.secondary : palette.primary) : (isPast ? .secondary : .primary)
    }
    private var secondaryColor: Color { style == .solid ? palette.secondary : .secondary }
    private var barColor: Color { Color.hex(row.colorHex, fallback: palette.blue) }
    private var mergeIcon: String {
        if case .inference = event.mergeProvenance { return "sparkles" }
        return "checkmark.circle"
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Text(row.timeText)
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundStyle(secondaryColor)
                    .frame(width: 52, alignment: .trailing)
                    .padding(.top, 1)
                Capsule().fill(barColor).frame(width: 4)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(row.title)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(titleColor)
                            .lineLimit(1)
                        if row.kind == .current { Pill(text: "Now", fg: palette.pillText, bg: palette.pillBackground) }
                        if isNext {
                            Pill(text: PopupText.countdown(until: row.start, now: now),
                                 fg: palette.chipText, bg: palette.chipBackground)
                        }
                        Spacer(minLength: 0)
                    }
                    Text(row.metaText)
                        .font(.system(size: 12)).foregroundStyle(secondaryColor).lineLimit(1)
                    if let summary = row.mergeSummaryText {
                        HStack(spacing: 6) {
                            Button { isExpanded.toggle() } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 9, weight: .semibold))
                                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                                    Image(systemName: mergeIcon).font(.system(size: 11))
                                    Text(summary).font(.system(size: 11)).lineLimit(1)
                                }
                                .foregroundStyle(secondaryColor)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help(row.mergeTooltip ?? summary)
                            .accessibilityLabel(summary)
                            .accessibilityHint(isExpanded ? "Collapse merged events" : "Expand merged events")
                            .accessibilityAddTraits(.isButton)
                            Menu {
                                Button("Unmerge all") { onUnmerge(event) }
                                    .accessibilityLabel("Unmerge all events in this group")
                            } label: {
                                Image(systemName: "ellipsis.circle")
                                    .font(.system(size: 11)).foregroundStyle(secondaryColor)
                            }
                            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                            .accessibilityLabel("\(summary). Actions")
                        }
                    }
                    if row.kind == .current {
                        ProgressBar(fraction: PopupText.progress(start: row.start, end: row.end, now: now), palette: palette)
                            .padding(.top, 4)
                    }
                }
                if row.kind == .current || isNext, let url = row.joinURL {
                    // Same compact button for the meeting in progress and the next one; the provider
                    // name ("Join Zoom") is in the tooltip and the VoiceOver label.
                    JoinButton(title: "Join", url: url, eventTitle: row.title, palette: palette, onJoin: onJoin)
                        .help(JoinLabel.text(for: url))
                        .accessibilityHint(JoinLabel.text(for: url))
                }
            }
            if row.mergeSummaryText != nil, isExpanded {
                VStack(alignment: .leading, spacing: 10) {
                    Divider()
                    ForEach(row.memberRows) { member in
                        memberRow(member)
                        if member.id != row.memberRows.last?.id { Divider() }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(12)
        .modifier(CardSurface(style: style, isNext: isNext, palette: palette, strongBorder: strongBorder))
        // The glass style's background isn't hit-testable, so without this a right-click only reaches the menu
        // when it lands on text or an icon.
        .contentShape(RoundedRectangle(cornerRadius: CardSurface.radius, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilityText)
        .contextMenu {
            if row.isMerged {
                Button("Unmerge all") { onUnmerge(event) }
                    .accessibilityLabel("Unmerge all events in this group")
            }
            ForEach(candidates) { other in
                Button("Merge with \u{201C}\(other.title)\u{201D} (\(PopupText.clock(other.start)))") { onMerge(event, other) }
            }
        }
    }

    private func memberRow(_ member: MergedMemberRow) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(member.title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(titleColor)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text([member.calendarLabel, member.timeText].filter { !$0.isEmpty }.joined(separator: " \u{00B7} "))
                .font(.system(size: 11))
                .foregroundStyle(secondaryColor)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                if member.copyCount > 1 {
                    Text("\(member.copyCount) copies")
                        .font(.system(size: 11))
                        .foregroundStyle(secondaryColor)
                }
                Spacer(minLength: 0)
                Button {
                    onSeparate(event, member.members)
                } label: {
                    Label("Split off", systemImage: "arrow.triangle.branch").font(.system(size: 11))
                }
                .buttonStyle(.bordered).controlSize(.small)
                .fixedSize()
                .help("Show this as its own event")
                .accessibilityLabel(member.copyCount > 1
                    ? "Split off: \(member.title), \(member.copyCount) copies" : "Split off: \(member.title)")
            }
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityValue(member.isShown ? "Shown on card" : "")
    }

    private var accessibilityText: String {
        var parts = [row.title]
        if row.kind == .allDay {
            parts.append("all day")
        } else {
            let r = PopupText.range(row.shownStart ?? row.start, row.end).replacingOccurrences(of: " – ", with: " to ")
            parts.append(r)
        }
        if isNext { parts.append("in " + PopupText.spokenDuration(row.start.timeIntervalSince(now))) }
        if row.kind == .current { parts.append("in progress") }
        if isPast { parts.append("finished") }
        if let calendarTitle { parts.append("\(calendarTitle) calendar") }
        if let summary = row.mergeSummaryText { parts.append(summary) }
        return parts.joined(separator: ", ")
    }
}

private struct Pill: View {
    let text: String, fg: Color, bg: Color
    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold).monospacedDigit())
            .foregroundStyle(fg)
            .padding(.horizontal, 8).padding(.vertical, 2)
            .background(bg, in: Capsule())
            .fixedSize()
    }
}

private struct ProgressBar: View {
    let fraction: Double
    let palette: PopupPalette
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(palette.progressTrack)
                Capsule().fill(palette.blue).frame(width: geo.size.width * fraction)
            }
        }
        .frame(height: 3)
        .accessibilityHidden(true)
    }
}

private struct JoinButton: View {
    let title: String
    let url: URL
    let eventTitle: String
    let palette: PopupPalette
    let onJoin: (URL) -> Void

    var body: some View {
        Button { onJoin(url) } label: {
            HStack(spacing: 5) {
                Image(systemName: "video.fill").font(.system(size: 11, weight: .semibold))
                Text(title).font(.system(size: 12, weight: .semibold))
            }
            .foregroundStyle(palette.joinText)
            .padding(.horizontal, 12)
            .frame(height: 28)
            .background(palette.blue, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("Join \(eventTitle)")
    }
}

/// Hover and pressed feedback for the solid Join capsule.
private struct PressableStyle: ButtonStyle {
    @State private var hovering = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .brightness(configuration.isPressed ? -0.1 : (hovering ? 0.08 : 0))
            .onHover { hovering = $0 }
    }
}
