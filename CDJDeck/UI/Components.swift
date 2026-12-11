import SwiftUI

/// Square-ish button used across the panels.
struct PadButton: View {
    @Environment(\.theme) var t
    let title: String
    var subtitle: String?
    var on = false
    var onColor = Theme.lime
    var enabled = true
    var height: CGFloat = 48
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 1) {
                Text(title)
                    .font(.ui(subtitle == nil ? 14 : 13, on ? .bold : .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                if let subtitle {
                    Text(subtitle).font(.ui(10, .medium)).opacity(0.75).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
            .foregroundColor(on ? Theme.ink : t.text)
            .card(radius: 12, fill: on ? onColor : t.inset)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
    }
}

/// Pad that is on only while it is held: how an effect lever behaves.
struct HoldPad: View {
    @Environment(\.theme) var t
    let title: String
    var subtitle: String?
    var color = Theme.orange
    var height: CGFloat = 48
    let changed: (Bool) -> Void

    @State private var down = false

    var body: some View {
        VStack(spacing: 1) {
            Text(title).font(.ui(16)).lineLimit(1).minimumScaleFactor(0.6)
            if let subtitle {
                Text(subtitle).font(.ui(10, .medium)).opacity(0.75).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
        .foregroundColor(down ? Theme.ink : t.text)
        .card(radius: 12, fill: down ? color : t.inset)
        .contentShape(Rectangle())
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

/// Round knob. Drag up or down to turn it; double tap puts it back.
struct Knob: View {
    @Environment(\.theme) var t
    let title: String
    /// Current value, in `range`.
    let value: Double
    var range: ClosedRange<Double> = 0...1
    /// Where the dot sits when nothing is set.
    var neutral: Double = 0
    var color = Theme.orange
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
            ZStack {
                Circle().fill(t.inset)
                Circle().stroke(t.line, lineWidth: 1.5)
                // Travel arc.
                Circle()
                    .trim(from: 0.15, to: 0.85)
                    .stroke(t.dim.opacity(0.35), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(90))
                    .padding(6)
                Circle()
                    .trim(from: min(0.15 + 0.7 * neutralFraction, 0.15 + 0.7 * fraction),
                          to: max(0.15 + 0.7 * neutralFraction, 0.15 + 0.7 * fraction))
                    .stroke(color, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(90))
                    .padding(6)
                // Pointer.
                Capsule()
                    .fill(color)
                    .frame(width: 3, height: size * 0.3)
                    .offset(y: -size * 0.17)
                    .rotationEffect(.degrees(-126 + 252 * fraction))
                Text(caption ?? "")
                    .font(.mono(12))
                    .offset(y: size * 0.3)
            }
            .frame(width: size, height: size)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { move in
                        let span = range.upperBound - range.lowerBound
                        let start = dragStart ?? value
                        if dragStart == nil { dragStart = value }
                        let delta = -move.translation.height / 160 * span
                        changed(min(max(start + delta, range.lowerBound), range.upperBound))
                    }
                    .onEnded { _ in dragStart = nil }
            )
            .onTapGesture(count: 2) { changed(neutral) }
            Text(title).font(.ui(11)).tracking(0.8).foregroundColor(t.dim)
        }
    }

    private var neutralFraction: Double {
        let span = range.upperBound - range.lowerBound
        guard span > 0 else { return 0 }
        return (neutral - range.lowerBound) / span
    }
}

/// Vertical fader, as on a mixer's isolator.
struct FaderV: View {
    @Environment(\.theme) var t
    let title: String
    let value: Double
    var range: ClosedRange<Double> = 0...2
    var neutral: Double = 1
    var color = Theme.cyan
    var caption: String?
    let changed: (Double) -> Void

    @State private var dragStart: Double?

    var body: some View {
        VStack(spacing: 5) {
            GeometryReader { geo in
                let span = range.upperBound - range.lowerBound
                let fraction = span > 0 ? (value - range.lowerBound) / span : 0
                let neutralY = geo.size.height * (1 - (neutral - range.lowerBound) / span)
                let y = geo.size.height * (1 - fraction)
                ZStack(alignment: .top) {
                    RoundedRectangle(cornerRadius: 8).fill(t.inset)
                    RoundedRectangle(cornerRadius: 8).stroke(t.line, lineWidth: 1.5)
                    Rectangle()
                        .fill(color.opacity(0.75))
                        .frame(height: abs(y - neutralY))
                        .offset(y: min(y, neutralY))
                    Rectangle().fill(t.dim.opacity(0.5)).frame(height: 1).offset(y: neutralY)
                    Capsule()
                        .fill(t.text)
                        .frame(height: 7)
                        .overlay(Capsule().stroke(t.line, lineWidth: 1))
                        .offset(y: max(0, min(geo.size.height - 7, y - 3.5)))
                }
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
            if let caption {
                Text(caption).font(.mono(11)).foregroundColor(t.dim)
            }
            Text(title).font(.ui(11)).tracking(0.8)
        }
    }
}

/// Horizontal level meter.
struct LevelMeter: View {
    @Environment(\.theme) var t
    let level: Double
    var vertical = false

    var body: some View {
        GeometryReader { geo in
            let filled = min(1, max(0, level))
            ZStack(alignment: vertical ? .bottom : .leading) {
                RoundedRectangle(cornerRadius: 4).fill(t.inset)
                RoundedRectangle(cornerRadius: 4)
                    .fill(LinearGradient(colors: [Theme.green, Theme.yellow, Theme.red],
                                         startPoint: vertical ? .bottom : .leading,
                                         endPoint: vertical ? .top : .trailing))
                    .frame(width: vertical ? nil : geo.size.width * filled,
                           height: vertical ? geo.size.height * filled : nil)
                RoundedRectangle(cornerRadius: 4).stroke(t.line, lineWidth: 1)
            }
        }
    }
}

/// Small caption above a group of controls.
struct SectionTitle: View {
    @Environment(\.theme) var t
    let text: String
    var trailing: String?

    var body: some View {
        HStack {
            Text(text).font(.ui(11)).tracking(1.2).foregroundColor(t.dim)
            Spacer()
            if let trailing {
                Text(trailing).font(.mono(11)).foregroundColor(t.accentText)
            }
        }
    }
}

/// Row of mutually exclusive choices.
struct SegmentRow<Value: Hashable>: View {
    @Environment(\.theme) var t
    let options: [(value: Value, label: String)]
    let selected: Value
    var color = Theme.orange
    var height: CGFloat = 38
    let changed: (Value) -> Void

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.value) { option in
                Button { changed(option.value) } label: {
                    Text(option.label)
                        .font(.ui(13))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .frame(maxWidth: .infinity, minHeight: height)
                        .foregroundColor(option.value == selected ? Theme.ink : t.text)
                        .background(RoundedRectangle(cornerRadius: 10)
                            .fill(option.value == selected ? color : Color.clear))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .card(radius: 13, fill: t.inset)
    }
}

/// Switch with a title and a line of explanation, for the setup screen.
struct SettingToggle: View {
    @Environment(\.theme) var t
    let title: String
    var hint: String?
    @Binding var value: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.ui(14))
                if let hint {
                    Text(hint).font(.ui(11, .medium)).foregroundColor(t.dim)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            Toggle("", isOn: $value).labelsHidden().tint(Theme.orange)
        }
        .padding(.vertical, 4)
    }
}

/// Slider with a title and a readout.
struct SettingSlider: View {
    @Environment(\.theme) var t
    let title: String
    var hint: String?
    let range: ClosedRange<Double>
    var step: Double = 0
    let format: (Double) -> String
    @Binding var value: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title).font(.ui(14))
                Spacer()
                Text(format(value)).font(.mono(13)).foregroundColor(t.accentText)
            }
            if step > 0 {
                Slider(value: $value, in: range, step: step).tint(Theme.orange)
            } else {
                Slider(value: $value, in: range).tint(Theme.orange)
            }
            if let hint {
                Text(hint).font(.ui(11, .medium)).foregroundColor(t.dim)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 2)
    }
}

/// Полоса под палец: нажал — включилось, ведёшь — крутится, отпустил —
/// отпустило. Главное отличие от ручки: не нужен второй палец на кнопке.
struct TouchStrip: View {
    @Environment(\.theme) var t
    let title: String
    let value: Double
    var range: ClosedRange<Double> = 0...1
    var bipolar = false
    var active = false
    var color = Theme.orange
    var height: CGFloat = 48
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
                RoundedRectangle(cornerRadius: 12).fill(t.inset)
                Rectangle()
                    .fill(color.opacity(active ? 0.32 : 0.16))
                    .frame(width: max(0, fillTo - fillFrom))
                    .offset(x: fillFrom)
                if bipolar {
                    Rectangle().fill(t.dim.opacity(0.45))
                        .frame(width: 1.5)
                        .offset(x: w / 2 - 0.75)
                }
                RoundedRectangle(cornerRadius: 7)
                    .fill(active ? color : t.dim)
                    .frame(width: pressed ? 14 : 10)
                    .offset(x: min(max(x - (pressed ? 7 : 5), 0), w - (pressed ? 14 : 10)))
                HStack(spacing: 6) {
                    Text(title).font(.ui(12)).tracking(0.6)
                        .foregroundColor(active ? t.text : t.dim)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    if let caption {
                        Text(caption).font(.mono(12)).foregroundColor(t.text)
                    }
                }
                .padding(.horizontal, 10)
                .frame(height: geo.size.height)
            }
            .overlay(RoundedRectangle(cornerRadius: 12)
                .stroke(active ? color : t.line, lineWidth: pressed ? 2.5 : 1.5))
            .contentShape(Rectangle())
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

/// Маленькая кнопка-замок рядом с полосой.
struct LockButton: View {
    @Environment(\.theme) var t
    let on: Bool
    var color = Theme.red
    var height: CGFloat = 34
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: on ? "lock.fill" : "lock.open")
                .font(.system(size: 13, weight: .bold))
                .frame(width: 40, height: height)
                .foregroundColor(on ? Theme.ink : t.dim)
                .card(radius: 10, fill: on ? color : t.inset)
        }
        .buttonStyle(.plain)
    }
}
