import SwiftUI
import UIKit

/// Экран эффектов: слева выбор эффекта и изолятор, справа большой XY-пад
/// (длина × глубина), ручки, доли такта и полоса, по которой эффект работает.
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
        VStack(spacing: 16) {
            PageHead(label: "эффекты", title: "Эффекты", note: tempoText)
            HStack(spacing: 14) {
                // На 768 точках в высоту три карточки целиком не помещаются,
                // поэтому колонка прокручивается, а не сминается.
                ScrollView(showsIndicators: false) { left }
                    .frame(width: 322)
                right
            }
        }
    }

    // MARK: Слева

    private var left: some View {
        VStack(spacing: 14) {
            VStack(spacing: 8) {
                SectionTitle(text: "01 · бит-эффекты", trailing: "\(FXKind.allCases.count)")
                LazyVGrid(columns: Array(repeating: GridItem(spacing: 6), count: 3), spacing: 6) {
                    ForEach(FXKind.allCases) { kind in
                        EffectTile(kind: kind, on: model.fxKind == kind) { model.setFXKind(kind) }
                    }
                }
            }
            .panel(14)

            VStack(spacing: 8) {
                SectionTitle(text: "02 · цвет звука", trailing: nil)
                LazyVGrid(columns: Array(repeating: GridItem(spacing: 6), count: 3), spacing: 6) {
                    ForEach(ColorFX.allCases) { kind in
                        PadButton(title: kind.name, on: model.colorKind == kind, height: 38) {
                            model.setColorKind(kind)
                        }
                    }
                }
                HStack(spacing: 6) {
                    TouchStrip(title: model.colorKind.name, value: model.filter, range: -1...1,
                               bipolar: true, active: abs(model.filter) > 0.03,
                               height: 42,
                               caption: abs(model.filter) < 0.03 ? "0"
                                : String(format: "%+.0f", model.filter * 100)) {
                        model.setFilter($0)
                    } released: {
                        model.releaseFilter()
                    }
                    LockButton(on: model.filterLatched, height: 42) { model.toggleFilterLatch() }
                }
            }
            .panel(14)

            VStack(spacing: 10) {
                SectionTitle(text: "03 · изолятор", trailing: "двойной тап — сброс")
                HStack(spacing: 10) {
                    FaderV(title: "низ", value: model.lowGain,
                           caption: gainText(model.lowGain)) { model.setBand(low: $0) }
                    FaderV(title: "серед", value: model.midGain,
                           caption: gainText(model.midGain)) { model.setBand(mid: $0) }
                    FaderV(title: "верх", value: model.highGain,
                           caption: gainText(model.highGain)) { model.setBand(high: $0) }
                    FaderV(title: "гром", value: model.trim,
                           caption: gainText(model.trim)) { model.setBand(trim: $0) }
                }
                .frame(minHeight: 108, maxHeight: .infinity)
                HStack(spacing: 10) {
                    Label11(text: "выход")
                    LevelMeter(level: model.fxMeter, segments: 24).frame(height: 8)
                }
                PadButton(title: "СБРОСИТЬ МИКШЕР", height: 38) { model.resetMixer() }
            }
            .frame(maxHeight: .infinity)
            .panel(14)
        }
    }

    private var tempoText: String {
        model.bpm > 0
            ? String(format: "%.2f BPM", model.bpm * model.core.tempo)
            : "темп на слух: ТАП BPM"
    }

    // MARK: Справа

    private var right: some View {
        VStack(spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                Text(model.fxKind.name.uppercased())
                    .font(.ui(22, .medium)).foregroundColor(t.strong)
                Text(model.fxKind.hint).font(.ui(12)).foregroundColor(t.dim)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                Tag(text: model.fxOn ? "идёт" : "выкл", color: model.fxOn ? t.accent : t.dim)
            }
            .frame(height: 32)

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

            HStack(spacing: 6) {
                Knob(title: "длина", value: beatsIndex, range: 0...Double(Self.beatSteps.count - 1),
                     neutral: 4, size: 72, caption: Self.beatLabel(model.fxBeats)) { value in
                    let i = Int(value.rounded())
                    model.setFXBeats(Self.beatSteps[min(max(i, 0), Self.beatSteps.count - 1)])
                }
                Knob(title: "глубина", value: model.fxDepth, range: 0...1, neutral: 0.5,
                     size: 72, caption: percent(model.fxDepth)) { model.setFXDepth($0) }
                Knob(title: "фильтр", value: model.filter, range: -1...1, neutral: 0,
                     size: 72, caption: filterText) { model.setFilter($0) }
                Knob(title: "сухой/мокрый", value: model.fxMix, range: 0...1, neutral: 0.9,
                     size: 72, caption: percent(model.fxMix)) { model.setFXMix($0) }
            }
            .frame(height: 124)

            HStack(spacing: 6) {
                ForEach(Self.beatSteps, id: \.self) { beats in
                    PadButton(title: Self.beatLabel(beats),
                              on: abs(model.fxBeats - beats) < 0.001, height: 40) {
                        model.setFXBeats(beats)
                    }
                }
            }

            HStack(spacing: 8) {
                Label11(text: "полоса")
                SegmentRow(options: FXBand.allCases.map { ($0, $0.name) },
                           selected: model.fxBand, height: 36) { model.setFXBand($0) }
                HoldPad(title: "держать", height: 44, tint: t.accent) { model.setFXOn($0) }
                    .frame(width: 118)
                PadButton(title: model.fxLatched ? "снять замок" : "замок",
                          on: model.fxLatched, height: 44, tint: t.accent) {
                    model.toggleFXLatch()
                }
                .frame(width: 138)
            }
            .frame(height: 44)
        }
        .panel(14)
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
        if value < 0.01 { return "-inf" }
        return String(format: "%+.0f", 20 * log10(value))
    }
}

/// XY-пад: по горизонтали длина эффекта в долях такта (встаёт на деления),
/// по вертикали глубина. Палец ведёт обе сразу.
///
/// Ручка идёт ровно за пальцем, а значение при этом встаёт на деление: если
/// рисовать ручку по делению, она прыгает и кажется, что пад тормозит.
/// Деление переключается с запасом в четверть колонки, чтобы на границе
/// не моргало, и отзывается коротким щелчком.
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
    @State private var touch: CGPoint?
    @State private var column: Int?
    private let tick = UIImpactFeedbackGenerator(style: .rigid)

    private var index: Int {
        steps.firstIndex(where: { abs($0 - beats) < 0.001 }) ?? steps.count / 2
    }

    private let axis: CGFloat = 28

    var body: some View {
        let theme = t
        let count = max(1, steps.count)
        let i = index
        let labels = labels
        let value = min(max(depth, 0), 1)
        let on = on
        let touch = touch
        GeometryReader { geo in
            Canvas { ctx, size in
                let field = CGSize(width: size.width, height: max(1, size.height - axis))
                let colW = field.width / CGFloat(count)
                let snapX = colW * (CGFloat(i) + 0.5)
                let x = touch.map { min(max($0.x, 0), size.width) } ?? snapX
                let y = field.height * CGFloat(1 - value)

                ctx.fill(Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 8),
                         with: .color(theme.inset))

                // Колонка выбранного деления.
                ctx.fill(Path(CGRect(x: colW * CGFloat(i), y: 0,
                                     width: colW, height: field.height)),
                         with: .color(theme.off.opacity(0.7)))

                // Точечная сетка.
                var dots = Path()
                let rows = 9
                for c in 0..<count {
                    for rI in 0..<rows {
                        let dx = colW * (CGFloat(c) + 0.5)
                        let dy = field.height * (CGFloat(rI) + 0.5) / CGFloat(rows)
                        dots.addEllipse(in: CGRect(x: dx - 1.6, y: dy - 1.6, width: 3.2, height: 3.2))
                    }
                }
                ctx.fill(dots, with: .color(theme.dim.opacity(0.45)))

                // Разделители колонок.
                var grid = Path()
                for c in 1..<count {
                    let gx = colW * CGFloat(c)
                    grid.move(to: CGPoint(x: gx, y: 0))
                    grid.addLine(to: CGPoint(x: gx, y: field.height))
                }
                ctx.stroke(grid, with: .color(theme.edge.opacity(0.6)), lineWidth: 1)

                // Перекрестие.
                var cross = Path()
                cross.move(to: CGPoint(x: x, y: 0)); cross.addLine(to: CGPoint(x: x, y: field.height))
                cross.move(to: CGPoint(x: 0, y: y)); cross.addLine(to: CGPoint(x: size.width, y: y))
                ctx.stroke(cross, with: .color(on ? theme.accent.opacity(0.65) : theme.dim.opacity(0.5)),
                           lineWidth: 1)

                // Столбик глубины от низа до ручки — видно, сколько набрано.
                ctx.fill(Path(CGRect(x: x - 1.5, y: y, width: 3, height: field.height - y)),
                         with: .color(on ? theme.accent.opacity(0.35) : theme.dim.opacity(0.25)))

                // Ручка.
                let color = on ? theme.accent : theme.strong
                let halo = min(54, field.height * 0.16)
                ctx.fill(Path(ellipseIn: CGRect(x: x - halo, y: y - halo,
                                                width: halo * 2, height: halo * 2)),
                         with: .color(color.opacity(on ? 0.18 : 0.08)))
                let rr = halo * 0.5
                let ring = CGRect(x: x - rr, y: y - rr, width: rr * 2, height: rr * 2)
                ctx.fill(Path(ellipseIn: ring), with: .color(theme.panel))
                ctx.stroke(Path(ellipseIn: ring), with: .color(color), lineWidth: 3)
                ctx.fill(Path(ellipseIn: CGRect(x: x - 4, y: y - 4, width: 8, height: 8)),
                         with: .color(color))

                // Подписи осей и живые значения.
                ctx.draw(Text("ГЛУБИНА").font(.ui(10)).tracking(1)
                            .foregroundColor(theme.dim),
                         at: CGPoint(x: 12, y: 15), anchor: .leading)
                ctx.draw(Text(String(format: "%@ · %.0f%%", labels[i], value * 100))
                            .font(.ui(11, .bold)).foregroundColor(theme.strong),
                         at: CGPoint(x: size.width - 12, y: 15), anchor: .trailing)

                // Шкала делений снизу.
                ctx.fill(Path(CGRect(x: 0, y: field.height, width: size.width, height: 1)),
                         with: .color(theme.edge))
                for (c, label) in labels.enumerated() where c < count {
                    let dx = colW * (CGFloat(c) + 0.5)
                    ctx.draw(Text(label)
                                .font(Font.ownFaces ? .dots(c == i ? 15 : 13) : .ui(12))
                                .foregroundColor(c == i ? theme.strong : theme.dim),
                             at: CGPoint(x: dx, y: field.height + axis / 2))
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(t.line, lineWidth: 1))
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { move in
                let fieldH = max(1, geo.size.height - axis)
                let colW = geo.size.width / CGFloat(count)
                let raw = Double(move.location.x / max(1, colW))
                // Запас на границе: уходим в соседнюю колонку, только когда
                // палец зашёл в неё на четверть.
                var c = min(max(Int(raw), 0), count - 1)
                if let held = column, abs(raw - (Double(held) + 0.5)) < 0.75 { c = held }
                let d = 1 - min(max(Double(move.location.y / fieldH), 0), 1)
                self.touch = move.location
                if column != c {
                    column = c
                    tick.impactOccurred(intensity: 0.6)
                }
                changed(steps[c], d)
                if !holding {
                    holding = true
                    tick.prepare()
                    pressed(true)
                }
            }.onEnded { _ in
                holding = false
                column = nil
                withAnimation(.easeOut(duration: 0.16)) { self.touch = nil }
                pressed(false)
            })
        }
    }
}

/// Плитка эффекта: имя, выбранная залита.
struct EffectTile: View {
    @Environment(\.theme) var t
    let kind: FXKind
    let on: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Text(kind.name.uppercased())
                    .font(.ui(11, on ? .bold : .regular)).tracking(t.tracking * 0.5)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .padding(.horizontal, 4)
                if kind.isTransport {
                    Circle().fill(on ? t.onFill.opacity(0.6) : t.accent)
                        .frame(width: 5, height: 5)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        .padding(6)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 40)
            .foregroundColor(on ? t.onFill : t.text)
            .background(RoundedRectangle(cornerRadius: 8).fill(on ? t.strong : Color.clear))
            .overlay(RoundedRectangle(cornerRadius: 8)
                .stroke(on ? Color.clear : t.edge, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
    }
}
