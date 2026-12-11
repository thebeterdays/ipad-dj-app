import SwiftUI

/// Экран эффектов: слева выбор эффекта и изолятор, справа большой XY-пад
/// (время × глубина), ручки, длина в долях такта и полоса, по которой
/// эффект работает.
struct EffectsView: View {
    @EnvironmentObject var model: DeckModel
    @Environment(\.theme) var t

    static let beatSteps: [Double] = [0.125, 0.25, 0.5, 0.75, 1, 2, 4]

    static func beatLabel(_ beats: Double) -> String {
        switch beats {
        case ..<0.2: return "1/8"
        case ..<0.4: return "1/4"
        case ..<0.6: return "1/2"
        case ..<0.9: return "3/4"
        default: return String(format: "%.0f", beats)
        }
    }

    static func step(_ kind: FXKind, _ delta: Int) -> FXKind {
        let all = FXKind.allCases
        let index = all.firstIndex(of: kind) ?? 0
        let next = (index + delta + all.count) % all.count
        return all[next]
    }

    var body: some View {
        HStack(spacing: 12) {
            left.frame(width: 330).panel()
            right.panel()
        }
    }

    // MARK: Слева

    private var left: some View {
        VStack(spacing: 8) {
            SectionTitle(text: "БИТ-ЭФФЕКТЫ · \(FXKind.allCases.count)", trailing: tempoText)
            LazyVGrid(columns: Array(repeating: GridItem(spacing: 6), count: 3), spacing: 6) {
                ForEach(FXKind.allCases) { kind in
                    EffectTile(kind: kind, on: model.fxKind == kind) { model.setFXKind(kind) }
                }
            }
            SectionTitle(text: "ЦВЕТ ЗВУКА", trailing: model.colorKind.hint)
            LazyVGrid(columns: Array(repeating: GridItem(spacing: 6), count: 3), spacing: 6) {
                ForEach(ColorFX.allCases) { kind in
                    PadButton(title: kind.name, on: model.colorKind == kind,
                              onColor: Theme.lime, height: 40) {
                        model.setColorKind(kind)
                    }
                }
            }
            HStack(spacing: 5) {
                TouchStrip(title: model.colorKind.name, value: model.filter, range: -1...1,
                           bipolar: true, active: abs(model.filter) > 0.03,
                           color: Theme.pink, height: 44,
                           caption: abs(model.filter) < 0.03 ? "центр"
                            : String(format: "%+.0f", model.filter * 100)) {
                    model.setFilter($0)
                } released: {
                    model.releaseFilter()
                }
                LockButton(on: model.filterLatched, color: Theme.pink, height: 44) {
                    model.toggleFilterLatch()
                }
            }
            SectionTitle(text: "ИЗОЛЯТОР", trailing: "двойной тап — сброс")
            HStack(spacing: 8) {
                FaderV(title: "НИЗ", value: model.lowGain, color: Theme.bandLow,
                       caption: gainText(model.lowGain)) { model.setBand(low: $0) }
                FaderV(title: "СЕРЕДИНА", value: model.midGain, color: Theme.bandMid,
                       caption: gainText(model.midGain)) { model.setBand(mid: $0) }
                FaderV(title: "ВЕРХ", value: model.highGain, color: Theme.bandHigh,
                       caption: gainText(model.highGain)) { model.setBand(high: $0) }
                FaderV(title: "ГРОМКОСТЬ", value: model.trim, color: Theme.yellow,
                       caption: gainText(model.trim)) { model.setBand(trim: $0) }
            }
            .frame(maxHeight: .infinity)
            LevelMeter(level: model.fxMeter).frame(height: 8)
            PadButton(title: "СБРОСИТЬ МИКШЕР", height: 40) { model.resetMixer() }
        }
    }

    private var tempoText: String {
        model.bpm > 0
            ? String(format: "%.2f BPM", model.bpm * model.core.tempo)
            : "темп на слух: ТАП BPM"
    }

    // MARK: Справа

    private var right: some View {
        VStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(model.fxKind.name).font(.ui(26))
                Text(model.fxKind.hint).font(.ui(13, .medium)).foregroundColor(t.dim)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                Text(model.fxOn ? "ИДЁТ" : "ВЫКЛ")
                    .font(.ui(12)).tracking(1)
                    .foregroundColor(model.fxOn ? Theme.ink : t.dim)
                    .padding(.horizontal, 10).frame(height: 28)
                    .background(Capsule().fill(model.fxOn ? Theme.orange : t.inset))
            }
            .frame(height: 40)

            FXPad(beats: model.fxBeats, depth: model.fxDepth, on: model.fxOn,
                  steps: Self.beatSteps, labels: Self.beatSteps.map(Self.beatLabel),
                  changed: { beats, depth in
                      if beats != model.fxBeats { model.setFXBeats(beats) }
                      model.setFXDepth(depth)
                  },
                  pressed: { down in
                      if down { model.setFXOn(true) } else { model.releaseFX() }
                  })
            .frame(maxHeight: .infinity)

            HStack(spacing: 4) {
                Knob(title: "ВРЕМЯ", value: beatsIndex, range: 0...Double(Self.beatSteps.count - 1),
                     neutral: 4, color: Theme.blue, size: 76,
                     caption: Self.beatLabel(model.fxBeats)) { value in
                    let i = Int(value.rounded())
                    model.setFXBeats(Self.beatSteps[min(max(i, 0), Self.beatSteps.count - 1)])
                }
                Knob(title: "ГЛУБИНА", value: model.fxDepth, range: 0...1, neutral: 0.5,
                     color: Theme.blue, size: 76,
                     caption: percent(model.fxDepth)) { model.setFXDepth($0) }
                Knob(title: "ФИЛЬТР", value: model.filter, range: -1...1, neutral: 0,
                     color: Theme.pink, size: 76,
                     caption: filterText) { model.setFilter($0) }
                Knob(title: "СУХОЙ / МОКРЫЙ", value: model.fxMix, range: 0...1, neutral: 0.9,
                     color: Theme.orange, size: 76,
                     caption: percent(model.fxMix)) { model.setFXMix($0) }
            }
            .frame(height: 108)

            HStack(spacing: 5) {
                ForEach(Self.beatSteps, id: \.self) { beats in
                    PadButton(title: Self.beatLabel(beats),
                              on: abs(model.fxBeats - beats) < 0.001,
                              onColor: Theme.lime, height: 44) {
                        model.setFXBeats(beats)
                    }
                }
            }

            HStack(spacing: 8) {
                Text("ПОЛОСА").font(.ui(11)).tracking(1).foregroundColor(t.dim)
                SegmentRow(options: FXBand.allCases.map { ($0, $0.name) },
                           selected: model.fxBand, color: Theme.yellow, height: 44) {
                    model.setFXBand($0)
                }
                HoldPad(title: "ДЕРЖАТЬ", color: Theme.orange, height: 52) { model.setFXOn($0) }
                    .frame(width: 110)
                PadButton(title: model.fxLatched ? "СНЯТЬ ЗАМОК" : "ЗАМОК",
                          on: model.fxLatched, onColor: Theme.red, height: 52) {
                    model.toggleFXLatch()
                }
                .frame(width: 140)
            }
            .frame(height: 52)
        }
    }

    private var beatsIndex: Double {
        Double(Self.beatSteps.firstIndex(where: { abs($0 - model.fxBeats) < 0.001 }) ?? 4)
    }

    private var filterText: String {
        if abs(model.filter) < 0.03 { return "выкл" }
        return model.filter > 0 ? "HP" : "LP"
    }

    private func percent(_ value: Double) -> String {
        String(format: "%.0f%%", value * 100)
    }

    private func gainText(_ value: Double) -> String {
        if value < 0.01 { return "—∞" }
        return String(format: "%+.0f", 20 * log10(value))
    }
}

/// XY-пад: по горизонтали длина эффекта в долях такта (встаёт на деления),
/// по вертикали глубина. Палец ведёт обе сразу — так на дизайне и так удобнее
/// всего на сенсорном экране.
struct FXPad: View {
    @Environment(\.theme) var t
    let beats: Double
    let depth: Double
    let on: Bool
    let steps: [Double]
    let labels: [String]
    let changed: (Double, Double) -> Void
    /// Палец лёг на пад и снялся: эффект идёт, пока держишь.
    var pressed: (Bool) -> Void = { _ in }

    @State private var holding = false

    private var index: Int {
        steps.firstIndex(where: { abs($0 - beats) < 0.001 }) ?? steps.count / 2
    }

    var body: some View {
        let theme = t
        let count = max(1, steps.count)
        let i = index
        let labels = labels
        let value = min(max(depth, 0), 1)
        let on = on
        GeometryReader { geo in
            Canvas { ctx, size in
                let axis: CGFloat = 26
                let field = CGSize(width: size.width, height: max(1, size.height - axis))
                let colW = field.width / CGFloat(count)
                let x = colW * (CGFloat(i) + 0.5)
                let y = field.height * CGFloat(1 - value)

                ctx.fill(Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 12),
                         with: .color(theme.waveBg))

                // Точечная сетка.
                var dots = Path()
                let rows = 6
                for c in 0..<count {
                    for rI in 0..<rows {
                        let dx = colW * (CGFloat(c) + 0.5)
                        let dy = field.height * (CGFloat(rI) + 0.5) / CGFloat(rows)
                        dots.addEllipse(in: CGRect(x: dx - 1.8, y: dy - 1.8, width: 3.6, height: 3.6))
                    }
                }
                ctx.fill(dots, with: .color(theme.dim.opacity(0.35)))

                // Перекрестие.
                var cross = Path()
                cross.move(to: CGPoint(x: x, y: 0)); cross.addLine(to: CGPoint(x: x, y: field.height))
                cross.move(to: CGPoint(x: 0, y: y)); cross.addLine(to: CGPoint(x: size.width, y: y))
                ctx.stroke(cross, with: .color(theme.dim.opacity(0.5)),
                           style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))

                // Ручка.
                let color = on ? Theme.orange : theme.dim
                let halo = min(60, field.height * 0.18)
                ctx.fill(Path(ellipseIn: CGRect(x: x - halo, y: y - halo, width: halo * 2, height: halo * 2)),
                         with: .color(color.opacity(0.2)))
                let rr = halo * 0.54
                ctx.fill(Path(ellipseIn: CGRect(x: x - rr, y: y - rr, width: rr * 2, height: rr * 2)),
                         with: .color(color))
                ctx.stroke(Path(ellipseIn: CGRect(x: x - rr, y: y - rr, width: rr * 2, height: rr * 2)),
                           with: .color(theme.text), lineWidth: 3)

                // Подписи осей.
                ctx.draw(Text("↑ ГЛУБИНА").font(.ui(11)).foregroundColor(theme.dim),
                         at: CGPoint(x: 12, y: 16), anchor: .leading)
                ctx.draw(Text("ДЛИНА (ДОЛИ ТАКТА) →").font(.ui(11)).foregroundColor(theme.dim),
                         at: CGPoint(x: size.width - 12, y: 16), anchor: .trailing)

                // Шкала делений снизу.
                ctx.fill(Path(CGRect(x: 0, y: field.height, width: size.width, height: 1.5)),
                         with: .color(theme.dim.opacity(0.3)))
                for (c, label) in labels.enumerated() where c < count {
                    let dx = colW * (CGFloat(c) + 0.5)
                    ctx.draw(Text(label).font(.mono(12))
                                .foregroundColor(c == i ? theme.text : theme.dim),
                             at: CGPoint(x: dx, y: field.height + axis / 2))
                }
            }
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(t.line, lineWidth: 1.5))
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { move in
                let axis: CGFloat = 26
                let fieldH = max(1, geo.size.height - axis)
                let colW = geo.size.width / CGFloat(count)
                let c = min(max(Int(move.location.x / max(1, colW)), 0), count - 1)
                let d = 1 - min(max(Double(move.location.y / fieldH), 0), 1)
                changed(steps[c], d)
                if !holding { holding = true; pressed(true) }
            }.onEnded { _ in
                holding = false
                pressed(false)
            })
        }
    }
}

/// Плитка эффекта: как в дизайне — имя, выбранная горит оранжевым.
struct EffectTile: View {
    @Environment(\.theme) var t
    let kind: FXKind
    let on: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Text(kind.name).font(.ui(13)).lineLimit(1).minimumScaleFactor(0.6)
                    .padding(.horizontal, 4)
                if kind.isTransport {
                    Circle().fill(on ? Theme.ink.opacity(0.5) : Theme.purple)
                        .frame(width: 6, height: 6)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        .padding(6)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 48)
            .foregroundColor(on ? Theme.ink : t.text)
            .card(radius: 12, fill: on ? Theme.orange : t.inset)
        }
        .buttonStyle(.plain)
    }
}
