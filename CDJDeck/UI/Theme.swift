import SwiftUI
import UIKit

/// Оформление одно — по канве Nothing, светлое и тёмное. Цвета берутся из
/// макета: чёрно-белая основа и единственный акцент — красный. Старая тема
/// CDJ с цветными кнопками убрана целиком, чтобы не держать два языка.
struct Theme {
    // Поверхности
    var bg: Color
    var panel: Color
    var inset: Color        // выделенная строка списка
    var off: Color          // незаполненная часть шкал
    var line: Color         // рамка панели, разделитель строки
    var edge: Color         // рамка кнопки

    // Текст
    var text: Color
    var strong: Color       // заголовки, активные заливки
    var dim: Color          // подписи
    var onFill: Color       // текст на чёрной (в тёмной — белой) заливке

    // Акценты
    var accent: Color       // заливка: красный макета
    var accentText: Color   // тот же красный, но читаемый как текст
    var ok: Color           // связь есть, ключ совпал

    /// Разрядка подписей: 0.08em при 11 px — это примерно 0.9 pt.
    var tracking: CGFloat = 0.9

    static let light = Theme(
        bg: Color(hex: 0xF5F5F5), panel: Color(hex: 0xFFFFFF), inset: Color(hex: 0xF0F0F0),
        off: Color(hex: 0xE0E0E0), line: Color(hex: 0xE8E8E8), edge: Color(hex: 0xCCCCCC),
        text: Color(hex: 0x1A1A1A), strong: Color(hex: 0x000000), dim: Color(hex: 0x666666),
        onFill: Color(hex: 0xFFFFFF),
        accent: Color(hex: 0xD71921), accentText: Color(hex: 0xB3141B), ok: Color(hex: 0x2E7D40))

    static let dark = Theme(
        bg: Color(hex: 0x000000), panel: Color(hex: 0x111111), inset: Color(hex: 0x1C1C1C),
        off: Color(hex: 0x333333), line: Color(hex: 0x2A2A2A), edge: Color(hex: 0x3A3A3A),
        text: Color(hex: 0xE8E8E8), strong: Color(hex: 0xFFFFFF), dim: Color(hex: 0x999999),
        onFill: Color(hex: 0x000000),
        accent: Color(hex: 0xD71921), accentText: Color(hex: 0xFF4452), ok: Color(hex: 0x4A9E5C))

    static func pick(dark: Bool) -> Theme { dark ? .dark : .light }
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

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

extension Font {
    /// Текст интерфейса русский, а в шрифтах макета кириллицы нет, поэтому
    /// текстом остаётся системный шрифт. Space Mono ставится только там, где
    /// строка заведомо из цифр и латиницы, а крупные числа рисуются точками
    /// (`DotNumber`) — так они не зависят от того, встал ли шрифт.
    static func ui(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight)
    }
    static func mono(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
    /// Space Mono: только латиница и цифры.
    static func latin(_ size: CGFloat) -> Font {
        .custom("SpaceMono-Bold", fixedSize: size)
    }
    /// Точечный шрифт Nothing: цифры, крупные заголовки, буквы меток.
    /// Кириллица в нём есть, но мелкий текст им не набирают — рассыпается.
    static func dots(_ size: CGFloat) -> Font {
        .custom("NothingFont", fixedSize: size)
    }

    /// Загрузились ли свои шрифты: видно в настройках, раз консоли нет.
    static let ownFaces: Bool = UIFont(name: "NothingFont", size: 12) != nil
    /// Высота цифры относительно кегля — замерено по шрифту.
    static let dotDigitHeight: CGFloat = 0.777
}
