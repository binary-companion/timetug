import AppKit
import SwiftUI

private struct SettingsCardBackground: ViewModifier {
    let cornerRadius: CGFloat

    func body(content: Content) -> some View {
        content
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: cornerRadius))
            .overlay(RoundedRectangle(cornerRadius: cornerRadius).stroke(Color(nsColor: .separatorColor)))
    }
}

extension View {
    /// The standard bordered settings card: control background with a separator stroke.
    func settingsCard(cornerRadius: CGFloat = 10) -> some View {
        modifier(SettingsCardBackground(cornerRadius: cornerRadius))
    }
}
