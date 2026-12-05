import SwiftUI

/// Effects screen: pick a beat effect on the left, shape the sound on the right.
struct EffectsView: View {
    @EnvironmentObject var model: DeckModel
    @Environment(\.theme) var t

    static let beatSteps: [Double] = [0.125, 0.25, 0.5, 1, 2, 4, 8]

    static func beatLabel(_ beats: Double) -> String {
        switch beats {
        case ..<0.2: return "1/8"
        case ..<0.4: return "1/4"
        case ..<0.75: return "1/2"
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
            VStack(spacing: 10) {
                SectionTitle(text: "БИТ-ЭФФЕКТЫ",
                             trailing: model.bpm > 0
                                ? String(format: "%.2f BPM · %@ бита", model.bpm * model.core.tempo,
                                         Self.beatLabel(model.fxBeats))
                                : "темп на слух: ТАП BPM")
                LazyVGrid(columns: Array(repeating: GridItem(spacing: 8), count: 3), spacing: 8) {
                    ForEach(FXKind.allCases) { kind in
                        EffectTile(kind: kind, on: model.fxKind == kind) { model.setFXKind(kind) }
                    }
                }
                Text(model.fxKind.hint).font(.ui(13, .medium)).foregroundColor(t.dim)
                    .frame(maxWidth: .infinity, alignment: .leading)
                SectionTitle(text: "ДЛИНА", trailing: nil)
                SegmentRow(options: Self.beatSteps.map { ($0, Self.beatLabel($0)) },
                           selected: model.fxBeats, height: 38) { model.setFXBeats($0) }
                Spacer(minLength: 0)
                LevelMeter(level: model.fxMeter).frame(height: 8)
                HStack(spacing: 8) {
                    HoldPad(title: "ДЕРЖАТЬ", subtitle: model.fxKind.name,
                            color: Theme.orange, height: 58) { model.setFXOn($0) }
                    PadButton(title: model.fxOn ? "ВЫКЛЮЧИТЬ" : "ЗАФИКСИРОВАТЬ",
                              on: model.fxOn, onColor: Theme.red, height: 58) {
                        model.setFXOn(!model.fxOn)
                    }
                }
            }
            .panel()

            VStack(spacing: 10) {
                SectionTitle(text: "МИКШЕР", trailing: "двойной тап — сброс")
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
                .frame(height: 300)
                Knob(title: "ЦВЕТНОЙ ФИЛЬТР", value: model.filter, range: -1...1, neutral: 0,
                     color: Theme.pink, size: 108,
                     caption: filterText) { model.setFilter($0) }
                Knob(title: "ГЛУБИНА ЭФФЕКТА", value: model.fxDepth, range: 0...1, neutral: 0.5,
                     color: Theme.orange, size: 84,
                     caption: String(format: "%.0f%%", model.fxDepth * 100)) { model.setFXDepth($0) }
                Spacer(minLength: 0)
                PadButton(title: "СБРОСИТЬ МИКШЕР", height: 42) { model.resetMixer() }
            }
            .frame(width: 320)
            .panel()
        }
    }

    private var filterText: String {
        if abs(model.filter) < 0.03 { return "выкл" }
        return model.filter > 0 ? "HP" : "LP"
    }

    private func gainText(_ value: Double) -> String {
        if value < 0.01 { return "—∞" }
        return String(format: "%+.0f", 20 * log10(value))
    }
}

struct EffectTile: View {
    @Environment(\.theme) var t
    let kind: FXKind
    let on: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Text(kind.name).font(.ui(14)).lineLimit(1).minimumScaleFactor(0.6)
                Text(kind.isTransport ? "платтер" : "звук")
                    .font(.ui(9, .medium)).opacity(0.7)
            }
            .frame(maxWidth: .infinity, minHeight: 54)
            .foregroundColor(on ? Theme.ink : t.text)
            .card(radius: 12, fill: on ? Theme.lime : t.inset)
        }
        .buttonStyle(.plain)
    }
}
