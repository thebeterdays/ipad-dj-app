import SwiftUI

/// Кнопка панели: прозрачная с рамкой, включённая — залита. Форма капсулы,
/// как в макете; подпись прописными в разрядку.
struct PadButton: View {
    @Environment(\.theme) var t
    let title: String
    var subtitle: String?
    var on = false
    var enabled = true
    var height: CGFloat = 44
    var tint: Color?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 0) {
                Text(title.uppercased())
                    .font(.ui(13, on ? .bold : .regular))
                    .tracking(t.tracking * 0.7)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if let subtitle {
                    Text(subtitle.uppercased())
                        .font(.ui(9))
                        .tracking(t.tracking * 0.5)
                        .opacity(0.7)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .foregroundColor(on ? t.onFill : (enabled ? t.text : t.dim))
            .background(Capsule().fill(on ? (tint ?? t.strong) : .clear))
            .overlay(Capsule().stroke(on ? .clear : t.edge, lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
    }
}

/// Кнопка, включённая только пока её держат: так ведёт себя рычаг эффекта.
struct HoldPad: View {
    @Environment(\.theme) var t
    let title: String
    var subtitle: String?
    var height: CGFloat = 44
    var tint: Color?
    let changed: (Bool) -> Void

    @State private var down = false

    var body: some View {
        VStack(spacing: 0) {
            Text(title.uppercased())
                .font(.ui(13, down ? .bold : .regular))
                .tracking(t.tracking * 0.7)
                .lineLimit(1).minimumScaleFactor(0.6)
            if let subtitle {
                Text(subtitle.uppercased()).font(.ui(9)).tracking(t.tracking * 0.5)
                    .opacity(0.7).lineLimit(1)
            }
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .foregroundColor(down ? t.onFill : t.text)
        .background(Capsule().fill(down ? (tint ?? t.accent) : .clear))
        .overlay(Capsule().stroke(down ? .clear : t.edge, lineWidth: 1))
        .contentShape(Capsule())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    guard !down else { return }
                    down = true
                    changed(true)
                }
                .onEnded { _ in
                    down = false
                    changed(false)
                }
        )
    }
}

/// Ручка из точек по макету: 25 точек на дуге в 270°, стрелка и красная ось.
/// Ведёшь вверх-вниз — крутится, двойное касание возвращает в середину.
struct Knob: View {
    @Environment(\.theme) var t
    let title: String
    let value: Double
    var range: ClosedRange<Double> = 0...1
    var neutral: Double = 0
    var size: CGFloat = 86
    var caption: String?
    let changed: (Double) -> Void

    @State private var dragStart: Double?

    private var fraction: Double {
        let span = range.upperBound - range.lowerBound
        guard span > 0 else { return 0 }
        return (value - range.lowerBound) / span
    }

    var body: some View {
        VStack(spacing: 4) {
            Canvas { ctx, size in
                drawDotKnob(&ctx, size: size, fraction: fraction,
                            ink: t.strong, idle: t.off, axis: t.accent)
            }
            .frame(width: size, height: size)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { move in
                        let span = range.upperBound - range.lowerBound
                        let start = dragStart ?? value
                        if dragStart == nil { dragStart = value }
                        // Чем медленнее ведёшь, тем мельче шаг: длинный ход
                        // даёт точность, короткий — скорость.
                        let delta = -move.translation.height / 180 * span
                        changed(min(max(start + delta, range.lowerBound), range.upperBound))
                    }
                    .onEnded { _ in dragStart = nil }
            )
            .onTapGesture(count: 2) { changed(neutral) }
            if let caption {
                Value(text: caption, size: 13, weight: .bold)
            }
            Label11(text: title)
        }
    }
}

/// Вертикальный фейдер темпа.
struct FaderV: View {
    @Environment(\.theme) var t
    let title: String
    let value: Double
    var range: ClosedRange<Double> = 0...2
    var neutral: Double = 1
    var caption: String?
    let changed: (Double) -> Void

    @State private var dragStart: Double?

    var body: some View {
        VStack(spacing: 6) {
            GeometryReader { geo in
                let span = range.upperBound - range.lowerBound
                let fraction = span > 0 ? (value - range.lowerBound) / span : 0
                let neutralY = geo.size.height * (1 - (neutral - range.lowerBound) / span)
                let y = geo.size.height * (1 - fraction)
                ZStack(alignment: .top) {
                    RoundedRectangle(cornerRadius: 6).fill(t.off)
                    Rectangle()
                        .fill(t.strong)
                        .frame(height: abs(y - neutralY))
                        .offset(y: min(y, neutralY))
                    Rectangle().fill(t.dim.opacity(0.6)).frame(height: 1).offset(y: neutralY)
                    Rectangle()
                        .fill(t.accent)
                        .frame(height: 4)
                        .offset(y: max(0, min(geo.size.height - 4, y - 2)))
                }
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 1)
                        .onChanged { move in
                            let start = dragStart ?? value
                            if dragStart == nil { dragStart = value }
                            let delta = -move.translation.height / geo.size.height * span
                            changed(min(max(start + delta, range.lowerBound), range.upperBound))
                        }
                        .onEnded { _ in dragStart = nil }
                )
                .onTapGesture(count: 2) { changed(neutral) }
            }
            if let caption { Value(text: caption, size: 12) }
            Label11(text: title)
        }
    }
}

/// Индикатор уровня сегментами: последние два сегмента красные — перегруз.
struct LevelMeter: View {
    @Environment(\.theme) var t
    let level: Double
    var vertical = false
    var segments = 16

    var body: some View {
        GeometryReader { geo in
            let gap: CGFloat = 2
            let total = vertical ? geo.size.height : geo.size.width
            let cell = max(1, (total - gap * CGFloat(segments - 1)) / CGFloat(segments))
            let filled = Int((Double(segments) * min(1, max(0, level))).rounded())
            let cells = (0..<segments).map { i -> (Bool, Color) in
                let lit = i < filled
                let hot = i >= segments - 2
                return (lit, hot ? t.accent : t.strong)
            }
            if vertical {
                VStack(spacing: gap) {
                    ForEach(Array(cells.enumerated().reversed()), id: \.offset) { _, cell2 in
                        Rectangle().fill(cell2.0 ? cell2.1 : t.off)
                            .frame(width: geo.size.width, height: cell)
                    }
                }
            } else {
                HStack(spacing: gap) {
                    ForEach(Array(cells.enumerated()), id: \.offset) { _, cell2 in
                        Rectangle().fill(cell2.0 ? cell2.1 : t.off)
                            .frame(width: cell, height: geo.size.height)
                    }
                }
            }
        }
    }
}

/// Подпись над группой с необязательным значением справа.
struct SectionTitle: View {
    @Environment(\.theme) var t
    let text: String
    var trailing: String?

    var body: some View {
        HStack(spacing: 8) {
            Label11(text: text)
            Spacer(minLength: 0)
            if let trailing {
                Label11(text: trailing, color: t.strong)
            }
        }
        .frame(height: 20)
    }
}

/// Ряд взаимоисключающих кнопок — капсулы из макета.
struct SegmentRow<Value: Hashable>: View {
    let options: [(value: Value, label: String)]
    let selected: Value
    var height: CGFloat = 36
    let changed: (Value) -> Void

    var body: some View {
        Pills(options: options.map { ($0.value, $0.label) },
              selected: selected, height: height, minWidth: 36, action: changed)
    }
}

/// Полоса под палец: нажал — включилось, ведёшь — меняется, отпустил —
/// отпустило. Главное отличие от ручки: не нужен второй палец на кнопке.
struct TouchStrip: View {
    @Environment(\.theme) var t
    let title: String
    let value: Double
    var range: ClosedRange<Double> = 0...1
    var bipolar = false
    var active = false
    var height: CGFloat = 44
    var caption: String?
    let changed: (Double) -> Void
    let released: () -> Void

    @State private var pressed = false

    var body: some View {
        GeometryReader { geo in
            let span = max(0.0001, range.upperBound - range.lowerBound)
            let f = CGFloat(min(max((value - range.lowerBound) / span, 0), 1))
            let w = geo.size.width
            let x = f * w
            let fillFrom = bipolar ? min(x, w / 2) : 0
            let fillTo = bipolar ? max(x, w / 2) : x
            ZStack(alignment: .topLeading) {
                Capsule().fill(t.panel)
                Rectangle()
                    .fill(active ? t.accent.opacity(0.16) : t.strong.opacity(0.08))
                    .frame(width: max(0, fillTo - fillFrom))
                    .offset(x: fillFrom)
                if bipolar {
                    Rectangle().fill(t.dim.opacity(0.5))
                        .frame(width: 1)
                        .offset(x: w / 2 - 0.5)
                }
                Capsule()
                    .fill(active ? t.accent : t.strong)
                    .frame(width: pressed ? 5 : 3)
                    .offset(x: min(max(x - (pressed ? 2.5 : 1.5), 0), w - (pressed ? 5 : 3)))
                HStack(spacing: 6) {
                    Label11(text: title, color: active ? t.text : t.dim)
                    Spacer(minLength: 0)
                    if let caption { Value(text: caption, size: 12, weight: .bold) }
                }
                .padding(.horizontal, 14)
                .frame(height: geo.size.height)
            }
            .clipShape(Capsule())
            .overlay(Capsule().stroke(active ? t.strong : t.edge, lineWidth: pressed ? 1.5 : 1))
            .contentShape(Capsule())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { move in
                    if !pressed { pressed = true }
                    let p = min(max(Double(move.location.x / max(1, w)), 0), 1)
                    changed(range.lowerBound + p * span)
                }
                .onEnded { _ in
                    pressed = false
                    released()
                })
        }
        .frame(height: height)
    }
}

/// Замочек рядом с полосой: держит значение после отпускания.
struct LockButton: View {
    @Environment(\.theme) var t
    let on: Bool
    var height: CGFloat = 44
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: on ? "lock.fill" : "lock.open")
                .font(.system(size: 13, weight: .bold))
                .frame(width: 44, height: height)
                .foregroundColor(on ? t.onFill : t.dim)
                .background(Capsule().fill(on ? t.strong : .clear))
                .overlay(Capsule().stroke(on ? .clear : t.edge, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
