import SwiftUI

/// Colours of design v2 (canvas "CDJ-850 Companion", Player screens).
struct Theme {
    let bg: Color
    let panel: Color
    let inset: Color       // buttons and wells inside panels
    let line: Color        // 1.5 px outlines
    let text: Color
    let dim: Color
    let accentText: Color
    let remain: Color
    let waveBg: Color
    let waveInk: Color     // waveform ahead of the playhead
    let waveDim: Color     // waveform already played

    static let light = Theme(
        bg: Color(hex: 0xEDEBE4), panel: Color(hex: 0xFAF9F5), inset: Color(hex: 0xFFFFFF),
        line: Color(hex: 0x151515), text: Color(hex: 0x151515), dim: Color(hex: 0x5A5A55),
        accentText: Color(hex: 0xC2410C), remain: Color(hex: 0x0B7FA0),
        waveBg: Color(hex: 0xFFFFFF), waveInk: Color(hex: 0x151515), waveDim: Color(hex: 0xB9B6AC))

    static let dark = Theme(
        bg: Color(hex: 0x11110F), panel: Color(hex: 0x1C1C19), inset: Color(hex: 0x272722),
        line: Color(hex: 0x4D4C44), text: Color(hex: 0xF4F1E8), dim: Color(hex: 0xA9A79D),
        accentText: Color(hex: 0xFF5A1F), remain: Color(hex: 0x2EC4E6),
        waveBg: Color(hex: 0x0C0C0A), waveInk: Color(hex: 0xF4F1E8), waveDim: Color(hex: 0x58564D))

    // Accents, the same in both themes.
    static let orange = Color(hex: 0xFF5A1F)
    static let blue = Color(hex: 0x2D5BFF)
    static let lime = Color(hex: 0xC6F135)
    static let yellow = Color(hex: 0xFFC21A)
    static let cyan = Color(hex: 0x2EC4E6)
    static let pink = Color(hex: 0xFF6FB5)
    static let green = Color(hex: 0x1FA64A)
    static let purple = Color(hex: 0x6D3FE0)
    static let graphite = Color(hex: 0x2B2B28)
    static let ink = Color(hex: 0x151515)     // text on bright accents

    static let cueColors: [Color] = [orange, blue, graphite, lime, yellow, pink, cyan, purple]
    static let cueWhiteText: Set<Int> = [1, 2, 7]
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: 1)
    }
}

private struct ThemeKey: EnvironmentKey {
    static let defaultValue = Theme.light
}

extension EnvironmentValues {
    var theme: Theme {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
}

extension Font {
    /// The design uses Space Grotesk and JetBrains Mono; system fonts stand in for now.
    static func ui(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight)
    }
    static func mono(_ size: CGFloat) -> Font {
        .system(size: size, weight: .bold, design: .monospaced)
    }
}

/// Panel: rounded card with the design's outline.
struct Card: ViewModifier {
    @Environment(\.theme) var t
    var radius: CGFloat = 18
    var fill: Color?
    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: radius).fill(fill ?? t.panel))
            .overlay(RoundedRectangle(cornerRadius: radius).stroke(t.line, lineWidth: 1.5))
    }
}

extension View {
    func card(radius: CGFloat = 18, fill: Color? = nil) -> some View {
        modifier(Card(radius: radius, fill: fill))
    }
    func panel() -> some View {
        padding(10).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).card()
    }
}

/// Square-ish button used across the bottom panels.
struct PadButton: View {
    @Environment(\.theme) var t
    let title: String
    var on = false
    var onColor = Theme.lime
    var enabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.ui(14, on ? .bold : .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: 48, maxHeight: 48)
                .foregroundColor(on ? Theme.ink : t.text)
                .card(radius: 12, fill: on ? onColor : t.inset)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
    }
}
