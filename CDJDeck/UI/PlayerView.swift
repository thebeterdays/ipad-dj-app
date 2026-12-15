import SwiftUI

/// Дека: трек, волна, метки и транспорт. Высоты посчитаны под 1024×768:
/// 768 − 40 отступы − 44 строка навигации − 16 зазор = 668 на экран.
struct PlayerView: View {
    @State private var zoom = 8.0

    var body: some View {
        VStack(spacing: 14) {
            DeckHeader().frame(height: 82)
            WavePanel(zoom: $zoom).frame(height: 244)
            HotCueRow().frame(height: 52)
            HStack(spacing: 14) {
                LoopPanel().frame(width: 268)
                TransportPanel().frame(width: 186)
                TempoPanel().frame(width: 228)
                FXQuickPanel()
            }
        }
    }
}

// MARK: - Шапка деки

/// Слева название, справа числа: BPM, тональность и время. Числа разделены
/// волосяной линией — как в макете, без отдельных карточек.
struct DeckHeader: View {
    @EnvironmentObject var model: DeckModel
    @Environment(\.theme) var t

    var body: some View {
        HStack(spacing: 0) {
            Cover(track: nil, image: model.cover, side: 56, radius: 8,
                  placeholder: model.loading ? "hourglass" : "waveform")
                .padding(.trailing, 14)
            VStack(alignment: .leading, spacing: 3) {
                Label11(text: model.playing ? "сейчас играет" : "в деке")
                Text(model.trackTitle)
                    .font(.ui(26, .medium)).foregroundColor(t.strong)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Text(model.trackArtist.isEmpty ? model.trackFormat
                                               : "\(model.trackArtist) · \(model.trackFormat)")
                    .font(.ui(12)).foregroundColor(t.dim).lineLimit(1)
            }
            Spacer(minLength: 12)
            numberBlock(title: "bpm", value: model.playedBPMText, pitch: 3.8, width: 128,
                        note: model.bpm > 0 ? String(format: "ориг %.2f", model.bpm) : "нет сетки")
            divider
            numberBlock(title: "такт", value: model.beatText, pitch: 2.8, width: 92,
                        note: model.quantize ? "квантайз" : "свободно")
            divider
            Button { model.showRemain.toggle() } label: {
                numberBlock(title: model.showRemain ? "осталось" : "прошло",
                            value: model.showRemain ? model.remainText : model.elapsedText,
                            pitch: 3.2, width: 150,
                            note: model.showRemain ? model.elapsedText : model.remainText,
                            accent: model.showRemain)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .panel(16)
    }

    private var divider: some View {
        Rectangle().fill(t.line).frame(width: 1, height: 52).padding(.horizontal, 16)
    }

    private func numberBlock(title: String, value: String, pitch: CGFloat, width: CGFloat,
                             note: String, accent: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label11(text: title)
            DotNumber(text: value, pitch: pitch, color: accent ? t.accent : t.strong)
            Text(note).font(.ui(10)).foregroundColor(t.dim).lineLimit(1)
        }
        .frame(width: width, alignment: .leading)
    }
}

// MARK: - Волна

struct WavePanel: View {
    @EnvironmentObject var model: DeckModel
    @Environment(\.theme) var t
    @Binding var zoom: Double

    private let steps: [Double] = [2, 4, 8, 16, 32]

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Label11(text: "волна")
                Spacer(minLength: 0)
                Label11(text: "такт \(model.beatText)")
                Pills(options: steps.map { ($0, "\(Int($0))с") }, selected: zoom,
                      height: 26, minWidth: 40) { zoom = $0 }
            }
            ZoomWave(seconds: zoom)
                .frame(maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(t.line, lineWidth: 1))
                .overlay {
                    if model.totalFrames <= 0 {
                        VStack(spacing: 8) {
                            Label11(text: "трека нет")
                            Text("Выберите трек на экране «Музыка»")
                                .font(.ui(13)).foregroundColor(t.dim)
                        }
                    }
                }
            OverviewWave().frame(height: 46)
        }
        .panel(14)
    }
}

// MARK: - Хот-кью

struct HotCueRow: View {
    var body: some View {
        HStack(spacing: 8) {
            ForEach(0..<8, id: \.self) { HotCueButton(index: $0) }
        }
    }
}

struct HotCueButton: View {
    @EnvironmentObject var model: DeckModel
    @Environment(\.theme) var t
    let index: Int

    var body: some View {
        let letter = String(Array("ABCDEFGH")[index])
        let frame = model.hotCues[index]
        let set = frame != nil
        Button { model.hotCue(index) } label: {
            VStack(spacing: 2) {
                Text(letter)
                    .font(Font.ownFaces ? .dots(18) : .ui(17, .bold))
                    .foregroundColor(set ? t.onFill : t.text)
                if let frame {
                    Text(model.clock(frame / model.fileRate, tenths: false))
                        .font(.ui(10)).foregroundColor(t.onFill.opacity(0.7))
                } else {
                    Text("пусто").font(.ui(10)).foregroundColor(t.dim)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 8).fill(set ? t.strong : .clear))
            .overlay(RoundedRectangle(cornerRadius: 8)
                .stroke(set ? Color.clear : t.edge, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .contextMenu {
            if set {
                Button(role: .destructive) { model.clearHotCue(index) } label: {
                    Text("Удалить метку \(letter)")
                }
            }
        }
    }
}

// MARK: - Луп

struct LoopPanel: View {
    @Environment(\.theme) var t
    @EnvironmentObject var model: DeckModel

    private var lengthText: String {
        if model.loopBeats > 0 {
            return model.loopBeats < 1 ? String(format: "%.2f бита", model.loopBeats)
                                       : String(format: "%.0f бита", model.loopBeats)
        }
        if model.loopOut > model.loopIn, model.loopIn >= 0 {
            return String(format: "%.2f с", (model.loopOut - model.loopIn) / model.fileRate)
        }
        return "нет"
    }

    var body: some View {
        VStack(spacing: 8) {
            SectionTitle(text: "луп", trailing: lengthText)
            HStack(spacing: 6) {
                PadButton(title: "IN", on: model.loopIn >= 0 && !model.loopOn, height: 38) {
                    model.tap(.loopIn)
                }
                PadButton(title: "OUT", height: 38) { model.tap(.loopOut) }
                PadButton(title: model.loopOn ? "EXIT" : "RELOOP", on: model.loopOn, height: 38) {
                    model.tap(.reloop)
                }
            }
            HStack(spacing: 6) {
                ForEach([1.0, 2.0, 4.0, 8.0], id: \.self) { beats in
                    PadButton(title: "\(Int(beats))",
                              on: model.loopOn && model.loopBeats == beats, height: 38) {
                        model.setBeatLoop(beats)
                    }
                }
            }
            HStack(spacing: 6) {
                PadButton(title: "/2", height: 38) { model.scaleLoop(0.5) }
                PadButton(title: "x2", height: 38) { model.scaleLoop(2) }
                PadButton(title: "<< 4", height: 38) { model.jumpBeats(-4) }
                PadButton(title: "4 >>", height: 38) { model.jumpBeats(4) }
            }
            HStack(spacing: 6) {
                PadButton(title: "SLIP", on: model.slip, height: 38) {
                    model.setSlip(!model.slip)
                }
                PadButton(title: "QUANT", on: model.quantize, height: 38) {
                    model.setQuantize(!model.quantize)
                }
            }
            Spacer(minLength: 0)
        }
        .panel(14)
    }
}

// MARK: - Транспорт

struct TransportPanel: View {
    @Environment(\.theme) var t
    @EnvironmentObject var model: DeckModel

    var body: some View {
        VStack(spacing: 8) {
            SectionTitle(text: "транспорт", trailing: model.reverse ? "реверс" : nil)
            PadButton(title: model.playing ? "PAUSE" : "PLAY", on: model.playing, height: 52) {
                model.tap(.play)
            }
            PadButton(title: "CUE", height: 42) { model.tap(.cue) }
            HStack(spacing: 6) {
                PadButton(title: "REV", on: model.reverse, height: 38) { model.tap(.direction) }
                PadButton(title: model.jogVinyl ? "VINYL" : "CDJ", on: model.jogVinyl,
                          height: 38) { model.tap(.jogMode) }
            }
            HStack(spacing: 6) {
                SearchPad(title: "<<", button: .searchBack)
                SearchPad(title: ">>", button: .searchFwd)
            }
            HStack(spacing: 6) {
                StateDot(on: model.touched, color: t.accent)
                Label11(text: model.touched ? "джог под рукой"
                                            : (model.slip ? "слип" : "джог свободен"))
                Spacer(minLength: 0)
            }
            Spacer(minLength: 0)
        }
        .panel(14)
    }
}

/// SEARCH работает, пока кнопку держат, — как на аппарате.
struct SearchPad: View {
    @EnvironmentObject var model: DeckModel
    let title: String
    let button: CDJButton

    var body: some View {
        HoldPad(title: title, height: 38) { down in
            model.core.search = down ? (button == .searchFwd ? 4 : -4) : 0
        }
    }
}

// MARK: - Темп

struct TempoPanel: View {
    @EnvironmentObject var model: DeckModel
    @Environment(\.theme) var t

    var body: some View {
        VStack(spacing: 8) {
            SectionTitle(text: "темп",
                         trailing: model.tempoRange == 100 ? "wide" : "±\(model.tempoRange)")
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                DotNumber(text: String(format: "%+.2f%%", model.tempoPercent), pitch: 3.4)
                Spacer(minLength: 0)
            }
            GeometryReader { geo in
                let x = geo.size.width * CGFloat(model.tempoRaw)
                ZStack(alignment: .leading) {
                    Capsule().fill(t.off)
                    Capsule().fill(t.strong).frame(width: max(0, x))
                    Capsule().fill(t.accent).frame(width: 4)
                        .offset(x: max(0, min(x - 2, geo.size.width - 4)))
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                    model.setTempoRaw(Double(value.location.x / geo.size.width))
                })
            }
            .frame(height: 12)
            HStack {
                Spacer(minLength: 0)
                Pills(options: [(6, "±6"), (10, "±10"), (16, "±16"), (100, "W")],
                      selected: model.tempoRange, height: 32, minWidth: 30) { model.setRange($0) }
                Spacer(minLength: 0)
            }
            PadButton(title: "MASTER TEMPO", on: model.masterTempo, height: 38) {
                model.settings.masterTempo.toggle()
            }
            PadButton(title: "ТАП BPM",
                      subtitle: model.bpm > 0 ? nil : String(format: "%.0f", model.settings.fallbackBPM),
                      height: 38) {
                model.tapTempo()
            }
            Spacer(minLength: 0)
        }
        .panel(14)
    }
}

// MARK: - Эффект, коротко

struct FXQuickPanel: View {
    @EnvironmentObject var model: DeckModel
    @Environment(\.theme) var t

    var body: some View {
        VStack(spacing: 8) {
            SectionTitle(text: "эффект", trailing: EffectsView.beatLabel(model.fxBeats))
            stepper(name: model.fxKind.name, big: true,
                    back: { model.setFXKind(EffectsView.step(model.fxKind, -1)) },
                    next: { model.setFXKind(EffectsView.step(model.fxKind, 1)) })
            stepper(name: model.colorKind.name, big: false,
                    back: { model.cycleColorKind(-1) },
                    next: { model.cycleColorKind(1) })
            HStack(spacing: 6) {
                TouchStrip(title: model.colorKind.name, value: model.filter, range: -1...1,
                           bipolar: true, active: abs(model.filter) > 0.03,
                           height: 42, caption: filterText) {
                    model.setFilter($0)
                } released: {
                    model.releaseFilter()
                }
                LockButton(on: model.filterLatched, height: 42) { model.toggleFilterLatch() }
            }
            HStack(spacing: 6) {
                TouchStrip(title: "держать эффект", value: model.fxDepth, active: model.fxOn,
                           height: 42,
                           caption: String(format: "%.0f%%", model.fxDepth * 100)) { value in
                    model.setFXDepth(value)
                    if !model.fxOn { model.setFXOn(true) }
                } released: {
                    model.releaseFX()
                }
                LockButton(on: model.fxLatched, height: 42) { model.toggleFXLatch() }
            }
            HStack(spacing: 10) {
                Label11(text: "выход")
                LevelMeter(level: model.fxMeter, segments: 20).frame(height: 8)
            }
            PadButton(title: "БОЛЬШОЙ ПАД", height: 38) { model.fxPadOpen = true }
            Spacer(minLength: 0)
        }
        .panel(14)
    }

    private var filterText: String {
        if abs(model.filter) < 0.03 { return "0" }
        return model.filter > 0 ? "+\(Int(model.filter * 100))" : "\(Int(model.filter * 100))"
    }

    private func stepper(name: String, big: Bool,
                         back: @escaping () -> Void, next: @escaping () -> Void) -> some View {
        HStack(spacing: 6) {
            stepButton("chevron.left", action: back)
            Text(name.uppercased())
                .font(.ui(big ? 13 : 11, big ? .bold : .regular))
                .tracking(t.tracking * 0.6)
                .foregroundColor(big ? t.strong : t.dim)
                .lineLimit(1).minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity)
            stepButton("chevron.right", action: next)
        }
    }

    private func stepButton(_ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .bold))
                .frame(width: 30, height: 30)
                .foregroundColor(t.text)
                .overlay(Circle().stroke(t.edge, lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
    }
}
