import SwiftUI

extension Color {
    /// "#RRGGBB" (sRGB); nil for anything else.
    init?(hex: String?) {
        guard var s = hex, s.hasPrefix("#") else { return nil }
        s.removeFirst()
        guard s.count == 6, s.allSatisfy(\.isASCII), s.allSatisfy(\.isHexDigit), let v = UInt32(s, radix: 16) else { return nil }
        self.init(.sRGB, red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255,
                  blue: Double(v & 0xFF) / 255, opacity: 1)
    }

    /// "#RRGGBB" (sRGB), or `fallback` when the string is missing or malformed.
    static func hex(_ hex: String?, fallback: Color = .accentColor) -> Color {
        Color(hex: hex) ?? fallback
    }
}
