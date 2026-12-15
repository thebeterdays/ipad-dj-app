import SwiftUI

// MARK: - Точечные цифры
//
// Крупные числа в макете набраны точечным шрифтом Doto. Шрифт переменный, и
// достанется ли из него нужное начертание на iPadOS 16 — вопрос без ответа,
// пока не поставишь на устройство. Поэтому цифры рисуются сами, той же
// сеткой точек, что и волна: выглядит заведомо одинаково и не зависит от
// того, встал шрифт или нет.

/// Знаки 5×7, строки сверху вниз. Узкие знаки занимают меньше столбцов.
private let dotGlyphs: [Character: [String]] = [
    "0": ["01110", "10001", "10011", "10101", "11001", "10001", "01110"],
    "1": ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
    "2": ["01110", "10001", "00001", "00010", "00100", "01000", "11111"],
    "3": ["11111", "00010", "00100", "00010", "00001", "10001", "01110"],
    "4": ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
    "5": ["11111", "10000", "11110", "00001", "00001", "10001", "01110"],
    "6": ["00110", "01000", "10000", "11110", "10001", "10001", "01110"],
    "7": ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
    "8": ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
    "9": ["01110", "10001", "10001", "01111", "00001", "00010", "01100"],
    "C": ["01110", "10001", "10000", "10000", "10000", "10001", "01110"],
    "D": ["11110", "10001", "10001", "10001", "10001", "10001", "11110"],
    "J": ["00111", "00010", "00010", "00010", "10010", "10010", "01100"],
    "%": ["11001", "11010", "00010", "00100", "01000", "01011", "10011"],
    "+": ["00000", "00100", "00100", "11111", "00100", "00100", "00000"],
    "-": ["000", "000", "000", "111", "000", "000", "000"],
    "−": ["000", "000", "000", "111", "000", "000", "000"],
    ".": ["00", "00", "00", "00", "00", "11", "11"],
    ",": ["00", "00", "00", "00", "00", "11", "11"],
    ":": ["00", "11", "11", "00", "11", "11", "00"],
    "·": ["00", "00", "00", "11", "11", "00", "00"],
    " ": ["00", "00", "00", "00", "00", "00", "00"],
    "?": ["01110", "10001", "00010", "00100", "00100", "00000", "00100"],
]

private func dotRows(_ ch: Character) -> [String] {
    dotGlyphs[ch] ?? dotGlyphs["?"]!
}

/// Число или короткая надпись точками. `pitch` — шаг сетки: высота знака
/// получается 6 шагов плюс точка, то есть примерно 7 шагов.
/// Точечные цифры и короткие надписи: шрифт Nothing, а если он почему-то
/// не поднялся — те же знаки, нарисованные по сетке 5×7. Шаг `pitch` —
/// расстояние между точками, от него считается и кегль, и высота строки.
struct DotNumber: View {
    @Environment(\.theme) var t
    let text: String
    var pitch: CGFloat = 5
    var color: Color?
    /// Пропорции шрифта: высота цифры 0.777 кегля, сетка знака — 7 точек.
    private var size: CGFloat { pitch * 9 }
    private var radius: CGFloat { pitch * 0.38 }

    private var columns: [[String]] { text.map(dotRows) }

    private var drawnWidth: CGFloat {
        let cells = columns.reduce(0) { $0 + ($1.first?.count ?? 0) }
        let gaps = max(0, columns.count - 1)
        return CGFloat(cells + gaps) * pitch + radius * 2 - pitch
    }

    private var height: CGFloat { size * Font.dotDigitHeight }

    var body: some View {
        let ink = color ?? t.strong
        if Font.ownFaces {
            Text(text)
                .font(.dots(size))
                .foregroundColor(ink)
                .fixedSize()
                // Цифра стоит в строке чуть ниже середины — подняли на глаз.
                .offset(y: -size * 0.03)
                .frame(height: height)
        } else {
            Canvas { ctx, _ in
                var path = Path()
                var x = radius
                for glyph in columns {
                    let wide = glyph.first?.count ?? 0
                    for (row, line) in glyph.enumerated() {
                        for (col, bit) in line.enumerated() where bit == "1" {
                            let cx = x + CGFloat(col) * pitch
                            let cy = radius + CGFloat(row) * pitch
                            path.addEllipse(in: CGRect(x: cx - radius, y: cy - radius,
                                                       width: radius * 2, height: radius * 2))
                        }
                    }
                    x += CGFloat(wide + 1) * pitch
                }
                ctx.fill(path, with: .color(ink))
            }
            .frame(width: drawnWidth, height: 6 * pitch + radius * 2)
            .accessibilityLabel(text)
        }
    }
}

struct Label11: View {
    @Environment(\.theme) var t
    let text: String
    var color: Color?
    var body: some View {
        Text(text.uppercased())
            .font(.ui(11, .semibold))
            .tracking(t.tracking)
            .foregroundColor(color ?? t.dim)
            .lineLimit(1)
    }
}

/// Значение моноширинным, как в макете.
struct Value: View {
    @Environment(\.theme) var t
    let text: String
    var size: CGFloat = 13
    var weight: Font.Weight = .regular
    var color: Color?
    var body: some View {
        Text(text).font(.mono(size, weight)).foregroundColor(color ?? t.text).lineLimit(1)
    }
}

/// Метка в скобках: [CONNECTED · USB MIDI].
struct Tag: View {
    @Environment(\.theme) var t
    let text: String
    var color: Color?
    var body: some View {
        Text("[" + text.uppercased() + "]")
            .font(.ui(11, .bold))
            .tracking(t.tracking)
            .foregroundColor(color ?? t.strong)
            .lineLimit(1)
    }
}

/// Шапка экрана: подпись, крупное название и место под действие справа.
struct PageHead<Trailing: View>: View {
    @Environment(\.theme) var t
    let label: String
    let title: String
    var note: String?
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .bottom, spacing: 20) {
            VStack(alignment: .leading, spacing: 4) {
                Label11(text: label)
                Text(title).font(.ui(30, .medium)).foregroundColor(t.strong).lineLimit(1)
            }
            if let note {
                Label11(text: note)
                    .padding(.bottom, 6)
            }
            Spacer(minLength: 0)
            trailing
        }
        .frame(height: 56)
    }
}

extension PageHead where Trailing == EmptyView {
    init(label: String, title: String, note: String? = nil) {
        self.init(label: label, title: title, note: note) { EmptyView() }
    }
}

// MARK: - Поверхности

/// Панель макета: белая карточка со скруглением 16 и волосяной рамкой.
struct Panel: ViewModifier {
    @Environment(\.theme) var t
    var padding: CGFloat = 16
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(RoundedRectangle(cornerRadius: 16).fill(t.panel))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(t.line, lineWidth: 1))
    }
}

extension View {
    func panel(_ padding: CGFloat = 16) -> some View { modifier(Panel(padding: padding)) }

    /// Разделитель строки внутри панели.
    func rowDivider(_ show: Bool = true) -> some View {
        overlay(alignment: .top) {
            if show { Divider().overlay(DividerColor()) }
        }
    }
}

private struct DividerColor: View {
    @Environment(\.theme) var t
    var body: some View { t.line }
}

/// Строка настроек: слева название и пояснение, справа управление.
struct KitRow<Control: View>: View {
    @Environment(\.theme) var t
    let title: String
    var note: String?
    var divider = true
    @ViewBuilder var control: Control

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.ui(15)).foregroundColor(t.text)
                    .fixedSize(horizontal: false, vertical: true)
                if let note {
                    Text(note).font(.ui(12)).foregroundColor(t.dim)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            control
        }
        .frame(minHeight: 48)
        .rowDivider(divider)
    }
}

// MARK: - Управление

/// Сегменты-капсулы: обойма с рамкой, внутри кнопки, выбранная залита.
struct Pills<Value: Hashable>: View {
    @Environment(\.theme) var t
    let options: [(Value, String)]
    let selected: Value
    var height: CGFloat = 36
    var minWidth: CGFloat = 44
    let action: (Value) -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.0) { value, title in
                let on = value == selected
                Button { action(value) } label: {
                    Text(title)
                        .font(.ui(12, on ? .bold : .regular))
                        .tracking(t.tracking * 0.5)
                        .foregroundColor(on ? t.onFill : t.dim)
                        .lineLimit(1)
                        .padding(.horizontal, 12)
                        .frame(minWidth: minWidth, maxWidth: .infinity)
                        .frame(height: height)
                        .background(Capsule().fill(on ? t.strong : .clear))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .fixedSize()
        .overlay(Capsule().stroke(t.edge, lineWidth: 1))
    }
}

/// Тумблер макета: 52×30, включённый залит, выключенный серый.
struct Switcher: View {
    @Environment(\.theme) var t
    let on: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Capsule()
                .fill(on ? t.strong : t.edge)
                .frame(width: 52, height: 30)
                .overlay(alignment: on ? .trailing : .leading) {
                    Circle()
                        .fill(on ? t.onFill : t.dim)
                        .frame(width: 22, height: 22)
                        .padding(4)
                }
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.14), value: on)
    }
}

/// Кнопка-капсула. Залитая — главное действие, с рамкой — обычное,
/// без рамки — служебное.
struct PillButton: View {
    @Environment(\.theme) var t
    let title: String
    var filled = false
    var bordered = true
    var height: CGFloat = 44
    var tint: Color?
    var enabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title.uppercased())
                .font(.ui(13, filled ? .bold : .regular))
                .tracking(t.tracking * 0.7)
                .foregroundColor(filled ? t.onFill : (enabled ? t.text : t.dim))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 14)
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .background(Capsule().fill(filled ? (tint ?? t.strong) : .clear))
                .overlay(Capsule().stroke(bordered && !filled ? t.edge : .clear, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

/// Кнопка-плашка со скруглением 8: сетка хот-кью и подобное.
struct SlabButton<Content: View>: View {
    @Environment(\.theme) var t
    var on = false
    var height: CGFloat = 52
    var tint: Color?
    let action: () -> Void
    @ViewBuilder var content: Content

    var body: some View {
        Button(action: action) {
            content
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .background(RoundedRectangle(cornerRadius: 8).fill(on ? (tint ?? t.strong) : .clear))
                .overlay(RoundedRectangle(cornerRadius: 8)
                    .stroke(on ? .clear : t.line, lineWidth: 1))
                .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
    }
}

/// Шкала сегментами: заполненная часть тёмная, остаток бледный.
struct SegBar: View {
    @Environment(\.theme) var t
    let value: Double            // 0…1
    var segments = 20
    var height: CGFloat = 10
    var tint: Color?

    var body: some View {
        GeometryReader { geo in
            let gap: CGFloat = 2
            let w = max(1, (geo.size.width - gap * CGFloat(segments - 1)) / CGFloat(segments))
            let filled = Int((Double(segments) * max(0, min(1, value))).rounded())
            HStack(spacing: gap) {
                ForEach(0..<segments, id: \.self) { i in
                    Rectangle()
                        .fill(i < filled ? (tint ?? t.strong) : t.off)
                        .frame(width: w, height: height)
                }
            }
        }
        .frame(height: height)
    }
}

/// Точка состояния: зелёная — есть, серая — нет.
struct StateDot: View {
    @Environment(\.theme) var t
    let on: Bool
    var size: CGFloat = 8
    var color: Color?
    var body: some View {
        Circle().fill(on ? (color ?? t.ok) : t.edge).frame(width: size, height: size)
    }
}

/// Шкала сегментами, которую ведут пальцем. Значение встаёт на деление:
/// попасть в точное число на планшете проще делениями, чем ползунком.
struct SegSlider: View {
    @Environment(\.theme) var t
    let value: Double
    var range: ClosedRange<Double> = 0...1
    var steps = 10
    var height: CGFloat = 12
    let changed: (Double) -> Void

    var body: some View {
        let span = max(0.0001, range.upperBound - range.lowerBound)
        let f = min(max((value - range.lowerBound) / span, 0), 1)
        GeometryReader { geo in
            let gap: CGFloat = 2
            let w = max(1, (geo.size.width - gap * CGFloat(steps - 1)) / CGFloat(steps))
            let filled = Int((Double(steps) * f).rounded())
            HStack(spacing: gap) {
                ForEach(0..<steps, id: \.self) { i in
                    Rectangle()
                        .fill(i < max(1, filled) ? t.strong : t.off)
                        .frame(width: w, height: height)
                }
            }
            .frame(height: geo.size.height, alignment: .center)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { move in
                let p = min(max(Double(move.location.x / max(1, geo.size.width)), 0), 1)
                let step = (p * Double(steps)).rounded(.up)
                changed(range.lowerBound + span * min(max(step / Double(steps), 0), 1))
            })
        }
        .frame(height: max(height, 32))
    }
}
