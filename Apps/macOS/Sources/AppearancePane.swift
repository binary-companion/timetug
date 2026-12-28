import SwiftUI

struct AppearancePane: View {
    @ObservedObject var settings: SettingsStore
    @ObservedObject var navigation: SettingsNavigation

    var body: some View {
        Form {
            Section(SettingsText.menuBarText) {
                VStack(spacing: 8) {
                    HStack(spacing: 20) {
                        ForEach(MenuBarDisplayMode.allCases, id: \.self) { mode in
                            MenuBarModeTile(mode: mode, isSelected: settings.menuBarMode == mode) {
                                settings.menuBarMode = mode
                            }
                        }
                    }
                    .settingsHighlight(.menuBarText, navigation: navigation)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
            }
            Section(SettingsText.popupCards) {
                VStack(spacing: 8) {
                    HStack(spacing: 20) {
                        ForEach(PopupCardStyle.available, id: \.self) { style in
                            PopupCardStyleTile(style: style, isSelected: settings.popupCardStyle == style) {
                                settings.popupCardStyle = style
                            }
                        }
                    }
                    .settingsHighlight(.popupCardStyle, navigation: navigation)
                    Text(PopupCardStyle.available.contains(.glass)
                         ? "Glass uses the system's Liquid Glass. Frosted and Solid work everywhere."
                         : "Frosted is translucent; Solid is opaque.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
            }
            Section("Light, Dark, or Auto") {
                VStack(spacing: 8) {
                    HStack(spacing: 20) {
                        ForEach([AppearanceMode.light, .dark, .auto], id: \.self) { mode in
                            AppearanceTile(mode: mode, isSelected: settings.appearanceMode == mode) {
                                settings.appearanceMode = mode
                            }
                        }
                    }
                    .settingsHighlight(.appearance, navigation: navigation)
                    Text("Auto matches your Mac's appearance.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
            }
        }
        .formStyle(.grouped)
    }
}
