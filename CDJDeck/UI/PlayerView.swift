import SwiftUI

/// The deck itself: track, waveform, cues and the transport.
struct PlayerView: View {
    @Environment(\.theme) var t
    @State private var zoom = 8.0

    var body: some View {
        VStack(spacing: 12) {
            TopRow().frame(height: 86)
            // С навигацией сверху по высоте тесно: волне достаётся меньше,
            // зато нижние панели не поджимаются.
            WavePanel(zoom: $zoom).frame(height: t.topNav ? 248 : 286)
            HotCueRow().frame(height: 54)
            HStack(spacing: 12) {
                LoopPanel()
                TransportPanel()
                TempoPanel()
                FXQuickPanel()
            }
        }
    }
}

// MARK: - Top row

struct TopRow: View {
    @EnvironmentObject var model: DeckModel
    @Environment(\.theme) var t

    var body: some View {
        HStack(spacing: 12) {
            // Track.
            HStack(spacing: 12) {
                Cover(track: nil, image: model.cover, side: 62, radius: 14,
                      placeholder: model.loading ? "hourglass" : "waveform")
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.trackTitle).font(.ui(20)).lineLimit(1)
                    Text(model.trackArtist.isEmpty ? model.trackFormat
                                                   : "\(model.trackArtist) · \(model.trackFormat)")
                        .font(.ui(13, .medium)).foregroundColor(t.dim).lineLimit(1)
                }
                Spacer(minLength: 0)
                if model.loading { ProgressView() }
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .card()

            // BPM.
            VStack(alignment: .leading, spacing: 0) {
                SectionTitle(text: "BPM", trailing: model.beatText)
                Spacer(minLength: 0)
                Text(model.playedBPMText).font(t.digits(26)).lineLimit(1).minimumScaleFactor(0.6)
                Text(model.bpm > 0 ? String(format: "ориг %.2f", model.bpm) : "нет сетки")
                    .font(.ui(10, .medium)).foregroundColor(t.dim)
            }
            .padding(.horizontal, 10).padding(.vertical, 8)
            .frame(width: 118).frame(maxHeight: .infinity)
            .card()

            // Tempo.
            VStack(alignment: .leading, spacing: 0) {
                SectionTitle(text: "TEMPO", trailing: model.tempoRange == 100 ? "WIDE" : "±\(model.tempoRange)")
                Spacer(minLength: 0)
                Text(String(format: "%+.2f%%", model.tempoPercent))
                    .font(t.digits(26)).lineLimit(1).minimumScaleFactor(0.6)
                Text(model.masterTempo ? "MASTER TEMPO" : "высота плывёт")
                    .font(.ui(10, .medium))
                    .foregroundColor(model.masterTempo ? t.green : t.dim)
            }
            .padding(.horizontal, 10).padding(.vertical, 8)
            .frame(width: 150).frame(maxHeight: .infinity)
            .card()

            // Jog.
            VStack(spacing: 2) {
                Text("JOG").font(.ui(10)).tracking(1)
                Text(model.jogVinyl ? "VINYL" : "CDJ").font(.ui(18))
                Text(model.touched ? "TOUCH" : (model.slip ? "SLIP" : " ")).font(.ui(11, .semibold))
            }
            .foregroundColor(.white)
            .frame(width: 82).frame(maxHeight: .infinity)
            .card(fill: model.touched ? t.purple : t.blue)

            // Time.
            VStack(alignment: .trailing, spacing: 0) {
                HStack {
                    Text(model.showRemain ? "REMAIN" : "ELAPSED")
                        .font(.ui(11)).tracking(1.1).foregroundColor(t.dim)
                    Spacer()
                    Text(model.showRemain ? model.elapsedText : model.remainText)
                        .font(.mono(11)).foregroundColor(t.dim)
                }
                Spacer(minLength: 0)
                Text(model.showRemain ? model.remainText : model.elapsedText)
                    .font(t.digits(30)).foregroundColor(model.showRemain ? t.remain : t.text)
                    .lineLimit(1).minimumScaleFactor(0.6)
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .frame(width: 196).frame(maxHeight: .infinity)
            .card()
            .onTapGesture { model.showRemain.toggle() }
        }
    }
}

// MARK: - Waveforms

struct WavePanel: View {
    @Environment(\.theme) var t
    @Binding var zoom: Double

    private let steps: [Double] = [2, 4, 8, 16, 32]

    var body: some View {
        VStack(spacing: 6) {
            ZoomWave(seconds: zoom)
                .frame(maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(t.line, lineWidth: 1.5))
                .overlay(alignment: .topTrailing) {
                    HStack(spacing: 4) {
                        zoomButton("minus") {
                            if let i = steps.firstIndex(of: zoom), i + 1 < steps.count { zoom = steps[i + 1] }
                        }
                        Text("\(Int(zoom)) с").font(.mono(10)).foregroundColor(t.dim)
                        zoomButton("plus") {
                            if let i = steps.firstIndex(of: zoom), i > 0 { zoom = steps[i - 1] }
                        }
                    }
                    .padding(6)
                }
            OverviewWave().frame(height: 54)
        }
        .panel()
    }

    private func zoomButton(_ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .bold))
                .frame(width: 22, height: 20)
                .foregroundColor(t.text)
                .card(radius: 6, fill: t.inset)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Hot cues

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
        let whiteText = t.cueWhiteText.contains(index)
        Button { model.hotCue(index) } label: {
            HStack(spacing: 6) {
                if frame == nil { Image(systemName: "plus").font(.system(size: 14, weight: .bold)) }
                Text(letter).font(.ui(20))
                if let frame {
                    Text(model.clock(frame / model.fileRate, tenths: false)).font(.mono(12))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundColor(frame == nil ? t.dim : (whiteText ? .white : t.ink))
            .background(RoundedRectangle(cornerRadius: 14)
                .fill(frame == nil ? Color.clear : t.cueColors[index]))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(
                frame == nil ? t.dim.opacity(0.6) : t.line,
                style: StrokeStyle(lineWidth: 1.5, dash: frame == nil ? [5, 4] : [])))
        }
        .buttonStyle(.plain)
        .contextMenu {
            if frame != nil {
                Button(role: .destructive) { model.clearHotCue(index) } label: {
                    Text("Удалить метку \(letter)")
                }
            }
        }
    }
}

// MARK: - Loop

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
        return "—"
    }

    var body: some View {
        VStack(spacing: 6) {
            SectionTitle(text: "ЛУП", trailing: lengthText)
            HStack(spacing: 5) {
                PadButton(title: "IN", on: model.loopIn >= 0 && !model.loopOn, height: 38) {
                    model.tap(.loopIn)
                }
                PadButton(title: "OUT", height: 38) { model.tap(.loopOut) }
                PadButton(title: model.loopOn ? "EXIT" : "RELOOP", on: model.loopOn, height: 38) {
                    model.tap(.reloop)
                }
            }
            HStack(spacing: 5) {
                ForEach([1.0, 2.0, 4.0, 8.0], id: \.self) { beats in
                    PadButton(title: "\(Int(beats))",
                              on: model.loopOn && model.loopBeats == beats,
                              onColor: t.lime, height: 38) {
                        model.setBeatLoop(beats)
                    }
                }
            }
            HStack(spacing: 5) {
                PadButton(title: "÷2", height: 38) { model.scaleLoop(0.5) }
                PadButton(title: "×2", height: 38) { model.scaleLoop(2) }
            }
            HStack(spacing: 5) {
                PadButton(title: "◄ 4", subtitle: "бита", height: 38) { model.jumpBeats(-4) }
                PadButton(title: "4 ►", subtitle: "бита", height: 38) { model.jumpBeats(4) }
            }
            HStack(spacing: 5) {
                PadButton(title: "SLIP", on: model.slip, onColor: t.purple, height: 38) {
                    model.setSlip(!model.slip)
                }
                PadButton(title: "QUANT", on: model.quantize, onColor: t.cyan, height: 38) {
                    model.setQuantize(!model.quantize)
                }
            }
        }
        .panel()
    }
}

// MARK: - Transport

struct TransportPanel: View {
    @Environment(\.theme) var t
    @EnvironmentObject var model: DeckModel

    var body: some View {
        VStack(spacing: 6) {
            SectionTitle(text: "ТРАНСПОРТ", trailing: model.reverse ? "REV" : nil)
            PadButton(title: model.playing ? "PAUSE" : "PLAY",
                      on: model.playing, onColor: t.orange, height: 56) {
                model.tap(.play)
            }
            PadButton(title: "CUE", onColor: t.yellow, height: 48) { model.tap(.cue) }
            HStack(spacing: 5) {
                PadButton(title: "REV", on: model.reverse, onColor: t.orange, height: 38) {
                    model.tap(.direction)
                }
                PadButton(title: model.jogVinyl ? "VINYL" : "CDJ",
                          on: model.jogVinyl, onColor: t.cyan, height: 38) {
                    model.tap(.jogMode)
                }
            }
            HStack(spacing: 5) {
                SearchPad(title: "◄◄", button: .searchBack)
                SearchPad(title: "►►", button: .searchFwd)
            }
            Spacer(minLength: 0)
        }
        .panel()
    }
}

/// SEARCH works while it is held, like on the unit.
struct SearchPad: View {
    @Environment(\.theme) var t
    @EnvironmentObject var model: DeckModel
    let title: String
    let button: CDJButton

    var body: some View {
        HoldPad(title: title, color: t.blue, height: 38) { down in
            if down { model.core.search = button == .searchFwd ? 4 : -4 } else { model.core.search = 0 }
        }
    }
}

// MARK: - Tempo

struct TempoPanel: View {
    @EnvironmentObject var model: DeckModel
    @Environment(\.theme) var t

    var body: some View {
        VStack(spacing: 6) {
            SectionTitle(text: "ТЕМПО", trailing: model.bpm > 0 ? nil : "нет сетки")
            Text(String(format: "%+.2f%%", model.tempoPercent)).font(t.digits(22)).lineLimit(1)
            GeometryReader { geo in
                let x = geo.size.width * CGFloat(model.tempoRaw)
                ZStack(alignment: .leading) {
                    t.inset
                    t.orange.frame(width: max(0, x))
                    Text("PITCH").font(.ui(12)).tracking(0.8).foregroundColor(t.ink)
                        .padding(.leading, 10)
                    t.line.frame(width: 4).offset(x: max(0, x - 2))
                }
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(t.line, lineWidth: 1.5))
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                    model.setTempoRaw(Double(value.location.x / geo.size.width))
                })
            }
            .frame(height: 36)
            SegmentRow(options: [(6, "±6"), (10, "±10"), (16, "±16"), (100, "WIDE")],
                       selected: model.tempoRange, height: 32) { model.setRange($0) }
            PadButton(title: "MASTER TEMPO", on: model.masterTempo, onColor: t.green, height: 38) {
                model.settings.masterTempo.toggle()
            }
            PadButton(title: "ТАП BPM",
                      subtitle: model.bpm > 0 ? nil : String(format: "%.0f", model.settings.fallbackBPM),
                      height: 34) {
                model.tapTempo()
            }
        }
        .panel()
    }
}

// MARK: - Effect, short version

struct FXQuickPanel: View {
    @EnvironmentObject var model: DeckModel
    @Environment(\.theme) var t

    var body: some View {
        VStack(spacing: 6) {
            SectionTitle(text: "ЭФФЕКТ", trailing: EffectsView.beatLabel(model.fxBeats))
            HStack(spacing: 5) {
                stepButton("chevron.left") { model.setFXKind(EffectsView.step(model.fxKind, -1)) }
                Text(model.fxKind.name)
                    .font(.ui(14)).lineLimit(1).minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity)
                stepButton("chevron.right") { model.setFXKind(EffectsView.step(model.fxKind, 1)) }
            }
            HStack(spacing: 5) {
                stepButton("chevron.left") { model.cycleColorKind(-1) }
                Text(model.colorKind.name)
                    .font(.ui(12)).foregroundColor(t.dim)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity)
                stepButton("chevron.right") { model.cycleColorKind(1) }
            }
            HStack(spacing: 5) {
                TouchStrip(title: model.colorKind.name, value: model.filter, range: -1...1,
                           bipolar: true, active: abs(model.filter) > 0.03,
                           color: t.pink, height: 44, caption: filterText) {
                    model.setFilter($0)
                } released: {
                    model.releaseFilter()
                }
                LockButton(on: model.filterLatched, color: t.pink, height: 44) {
                    model.toggleFilterLatch()
                }
            }
            HStack(spacing: 5) {
                TouchStrip(title: "ДЕРЖАТЬ ЭФФЕКТ", value: model.fxDepth, active: model.fxOn,
                           color: t.orange, height: 44,
                           caption: String(format: "%.0f%%", model.fxDepth * 100)) { value in
                    model.setFXDepth(value)
                    if !model.fxOn { model.setFXOn(true) }
                } released: {
                    model.releaseFX()
                }
                LockButton(on: model.fxLatched, height: 44) { model.toggleFXLatch() }
            }
            LevelMeter(level: model.fxMeter).frame(height: 6)
            PadButton(title: "БОЛЬШОЙ ПАД", height: 32) { model.fxPadOpen = true }
        }
        .panel()
    }

    private var filterText: String {
        if abs(model.filter) < 0.03 { return "—" }
        return model.filter > 0 ? "+\(Int(model.filter * 100))" : "\(Int(model.filter * 100))"
    }

    private func stepButton(_ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .bold))
                .frame(width: 30, height: 30)
                .foregroundColor(t.text)
                .card(radius: 8, fill: t.inset)
        }
        .buttonStyle(.plain)
    }
}
