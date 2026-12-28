import SwiftUI

// MARK: - Card surface

/// The card's chrome for each style. `glass` is native Liquid Glass; `frosted` is a thin material with a
/// hairline; `solid` is the opaque brand fill. Internal (not private) so Appearance settings' style
/// previews can render with the exact same materials as the real popup, not an approximation.
struct CardSurface: ViewModifier {
    let style: PopupCardStyle
    let isNext: Bool
    let palette: PopupPalette
    let strongBorder: Bool
    @Environment(\.colorScheme) private var scheme

    static let radius: CGFloat = 20
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: Self.radius, style: .continuous) }

    @ViewBuilder func body(content: Content) -> some View {
        switch style {
        case .glass:
            if #available(macOS 26.0, *) {
                content.glassEffect(isNext ? .regular.tint(palette.blue.opacity(0.35)) : .regular, in: shape)
            } else {
                frosted(content)
            }
        case .frosted:
            frosted(content)
        case .solid:
            content
                .background(isNext ? palette.blue.opacity(0.07) : Color.clear, in: shape)
                .background(palette.cardFill, in: shape)
                .overlay(shape.strokeBorder(isNext ? palette.blue : palette.cardBorder,
                                            lineWidth: isNext ? 1 : (strongBorder ? 1.5 : 0.5)))
        }
    }

    private func frosted(_ content: Content) -> some View {
        content
            .background(.ultraThinMaterial, in: shape)
            .overlay(isNext ? shape.fill(palette.blue.opacity(0.16)) : nil)
            .overlay(shape.strokeBorder(scheme == .dark ? Color.white.opacity(0.18) : Color.black.opacity(0.06), lineWidth: 0.5))
            .overlay(isNext ? shape.strokeBorder(palette.blue, lineWidth: 1) : nil)
    }
}

/// Lets neighbouring glass cards blend (macOS 26+); a plain pass-through otherwise.
struct CardGroup<Content: View>: View {
    let style: PopupCardStyle
    @ViewBuilder let content: Content

    var body: some View {
        if #available(macOS 26.0, *), style == .glass {
            GlassEffectContainer(spacing: 8) { content }
        } else {
            content
        }
    }
}
