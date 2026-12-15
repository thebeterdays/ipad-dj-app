import SwiftUI
import UIKit

/// Палитра. Две семьи: «CDJ» (макет v2) и «Nothing» — чёрно-белая с красным
/// акцентом, по канве пользователя. Акценты — часть темы, а не константы:
/// иначе в монохромной теме остались бы кислотные кнопки.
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

    // Акценты. По умолчанию — палитра CDJ; тема Nothing переопределяет их.
    var orange = Color(hex: 0xFF5A1F)      // главное действие, PLAY
    var blue = Color(hex: 0x2D5BFF)
    var lime = Color(hex: 0xC6F135)        // включено: петля, эффект
    var yellow = Color(hex: 0xFFC21A)      // метка cue
    var cyan = Color(hex: 0x2EC4E6)        // сетка, служебное
    var pink = Color(hex: 0xFF6FB5)
    var green = Color(hex: 0x1FA64A)
    var purple = Color(hex: 0x6D3FE0)
    var graphite = Color(hex: 0x2B2B28)
    var red = Color(hex: 0xE23B2E)         // ошибки, тормоз
    var ink = Color(hex: 0x151515)         // текст на ярких заливках
    var alertInk = Color(hex: 0x151515)    // текст на красной или жёлтой полосе
    var cueColors: [Color] = [Color(hex: 0xFF5A1F), Color(hex: 0x2D5BFF), Color(hex: 0x2B2B28),
                              Color(hex: 0xC6F135), Color(hex: 0xFFC21A), Color(hex: 0xFF6FB5),
                              Color(hex: 0x2EC4E6), Color(hex: 0x6D3FE0)]
    var cueWhiteText: Set<Int> = [1, 2, 7]
    var bandLow = Color(hex: 0xFF7A33)
    var bandMid = Color(hex: 0xC6F135)
    var bandHigh = Color(hex: 0x6ED8F0)
    /// Разрядка подписей: в Nothing она широкая, как в макете.
    var tracking: CGFloat = 1.2
    /// Крупные числа: в Nothing точечный Doto, в теме CDJ — обычный моно.
    var dotDigits = false
    /// Точечная графика (Nothing): волна столбиками из точек, ручки из точек.
    var dotted = false
    /// Навигация сверху строкой, как в макете, вместо колонки слева.
    var topNav = false
    /// Бегунок волны: в Nothing красный, отдельно от чёрно-белых заливок.
    var playhead: Color?
    /// Толщина обводки панелей: в макете Nothing это волосок.
    var lineWidth: CGFloat = 1.5
    /// Скругления: кнопка-плашка и сегментный переключатель.
    var padRadius: CGFloat = 12
    var pillRadius: CGFloat = 10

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


    /// Nothing, светлая: светлое поле, чёрные заливки, красный только акцентом.
    static let nothingLight = Theme(
        bg: Color(hex: 0xF5F5F5), panel: Color(hex: 0xFFFFFF), inset: Color(hex: 0xF5F5F5),
        line: Color(hex: 0xE2E2E2), text: Color(hex: 0x1A1A1A), dim: Color(hex: 0x666666),
        accentText: Color(hex: 0xB3141B), remain: Color(hex: 0x1A1A1A),
        waveBg: Color(hex: 0xFFFFFF), waveInk: Color(hex: 0x000000), waveDim: Color(hex: 0xC8C8C8),
        orange: Color(hex: 0x000000), blue: Color(hex: 0x000000), lime: Color(hex: 0x000000),
        yellow: Color(hex: 0xD71921), cyan: Color(hex: 0x666666), pink: Color(hex: 0xD71921),
        green: Color(hex: 0x2E7D40), purple: Color(hex: 0xD71921), graphite: Color(hex: 0x000000),
        red: Color(hex: 0xD71921), ink: Color(hex: 0xFFFFFF), alertInk: Color(hex: 0xFFFFFF),
        cueColors: Array(repeating: Color(hex: 0x000000), count: 8), cueWhiteText: [],
        bandLow: Color(hex: 0x000000), bandMid: Color(hex: 0x555555), bandHigh: Color(hex: 0x999999),
        tracking: 1.6, dotDigits: true, dotted: true, topNav: true, playhead: Color(hex: 0xD71921),
        lineWidth: 1, padRadius: 8, pillRadius: 999)

    /// Nothing, тёмная: чёрное поле, белые заливки, красный только акцентом.
    static let nothingDark = Theme(
        bg: Color(hex: 0x000000), panel: Color(hex: 0x111111), inset: Color(hex: 0x1A1A1A),
        line: Color(hex: 0x2A2A2A), text: Color(hex: 0xE8E8E8), dim: Color(hex: 0x999999),
        accentText: Color(hex: 0xFF4452), remain: Color(hex: 0xE8E8E8),
        waveBg: Color(hex: 0x000000), waveInk: Color(hex: 0xFFFFFF), waveDim: Color(hex: 0x333333),
        orange: Color(hex: 0xFFFFFF), blue: Color(hex: 0xFFFFFF), lime: Color(hex: 0xFFFFFF),
        yellow: Color(hex: 0xD71921), cyan: Color(hex: 0x999999), pink: Color(hex: 0xD71921),
        green: Color(hex: 0x4A9E5C), purple: Color(hex: 0xD71921), graphite: Color(hex: 0xFFFFFF),
        red: Color(hex: 0xD71921), ink: Color(hex: 0x000000), alertInk: Color(hex: 0xFFFFFF),
        cueColors: Array(repeating: Color(hex: 0xFFFFFF), count: 8), cueWhiteText: [],
        bandLow: Color(hex: 0xFFFFFF), bandMid: Color(hex: 0xAAAAAA), bandHigh: Color(hex: 0x666666),
        tracking: 1.6, dotDigits: true, dotted: true, topNav: true, playhead: Color(hex: 0xD71921),
        lineWidth: 1, padRadius: 8, pillRadius: 999)

    /// Выбор темы: семья плюс светлая или тёмная.
    static func pick(style: Int, dark: Bool) -> Theme {
        switch (style, dark) {
        case (1, false): return .nothingLight
        case (1, true): return .nothingDark
        case (_, true): return .dark
        default: return .light
        }
    }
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
    /// Текст интерфейса русский, а в шрифтах макета — Doto, Space Grotesk,
    /// Space Mono — кириллицы нет (проверено по таблицам символов). Поэтому
    /// текстом остаётся системный шрифт, а шрифты макета стоят там, где
    /// строка заведомо из цифр и латиницы: числа и подписи на волне.
    static func ui(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight)
    }
    static func mono(_ size: CGFloat) -> Font {
        .system(size: size, weight: .bold, design: .monospaced)
    }
    /// Space Mono: только для латиницы и цифр.
    static func latin(_ size: CGFloat) -> Font {
        .custom("SpaceMono-Bold", fixedSize: size)
    }
    /// Doto: точечные цифры из макета.
    static func dots(_ size: CGFloat) -> Font {
        .custom("Doto-ExtraBold", fixedSize: size)
    }

    /// Загрузились ли свои шрифты: видно в настройках, раз консоли нет.
    static var ownFaces: Bool {
        UIFont(name: "Doto-ExtraBold", size: 12) != nil
            && UIFont(name: "SpaceMono-Bold", size: 12) != nil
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
            .overlay(RoundedRectangle(cornerRadius: radius).stroke(t.line, lineWidth: t.lineWidth))
    }
}

extension Theme {
    /// Шрифт крупных чисел: BPM, время, марка в шапке.
    func digits(_ size: CGFloat) -> Font {
        dotDigits ? .dots(size) : .mono(size)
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
