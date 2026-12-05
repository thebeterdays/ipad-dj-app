import SwiftUI
import UniformTypeIdentifiers

/// Player screen of design v2, 1024×768 (iPad Pro 9.7 in landscape).
struct ContentView: View {
    @EnvironmentObject var model: DeckModel
    @AppStorage("theme") var themeChoice = 0     // 0 = as the iPad, 1 = light, 2 = dark
    @Environment(\.colorScheme) var scheme
    @State var picking = false

    var forcedScheme: ColorScheme? {
        switch themeChoice {
        case 1: return .light
        case 2: return .dark
        default: return nil
        }
    }

    var body: some View {
        let theme = scheme == .dark ? Theme.dark : Theme.light
        HStack(spacing: 14) {
            Sidebar(picking: $picking)
            VStack(spacing: 12) {
                TopRow().frame(height: 92)
                WavePanel().frame(height: 304)
                HotCueRow().frame(height: 60)
                HStack(spacing: 12) {
                    LoopPanel().frame(width: 340)
                    TempoPanel().frame(width: 238)
                    CDJPanel(themeChoice: $themeChoice)
                }
            }
        }
        .padding(16)
        .foregroundColor(theme.text)
        .background(theme.bg.ignoresSafeArea())
        .environment(\.theme, theme)
        .preferredColorScheme(forcedScheme)
        .statusBar(hidden: true)
        .fileImporter(isPresented: $picking, allowedContentTypes: [.audio]) { result in
            if case .success(let url) = result { model.load(url: url) }
        }
        .onAppear { model.start() }
    }
}

// MARK: - Sidebar

struct Sidebar: View {
    @EnvironmentObject var model: DeckModel
    @Environment(\.theme) var t
    @Binding var picking: Bool

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "waveform")
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(Theme.ink)
                .frame(width: 48, height: 48)
                .card(radius: 14, fill: Theme.orange)
                .padding(.bottom, 8)
            NavTile(icon: "play.fill", title: "PLAYER", on: true) {}
            NavTile(icon: "music.note", title: "LIBRARY") { picking = true }
            NavTile(icon: "slider.horizontal.3", title: "EFFECTS", enabled: false) {}
            NavTile(icon: "gearshape", title: "SETUP", enabled: false) {}
            Spacer()
            Circle()
                .fill(model.devices.isEmpty ? Color.gray : Theme.green)
                .frame(width: 10, height: 10)
                .overlay(Circle().stroke(t.line, lineWidth: 1.5))
            Text("CDJ-850").font(.ui(11))
            Text("DECK 1").font(.ui(11)).foregroundColor(t.dim)
        }
        .padding(.vertical, 12)
        .frame(width: 84)
        .frame(maxHeight: .infinity)
        .card()
    }
}

struct NavTile: View {
    @Environment(\.theme) var t
    let icon: String
    let title: String
    var on = false
    var enabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 20, weight: .semibold))
                Text(title).font(.ui(11)).tracking(0.6)
            }
            .frame(width: 68, height: 68)
            .foregroundColor(on ? Theme.ink : t.text)
            .background(RoundedRectangle(cornerRadius: 14).fill(on ? Theme.orange : Color.clear))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(on ? t.line : Color.clear, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
    }
}

// MARK: - Top row

struct TopRow: View {
    @EnvironmentObject var model: DeckModel
    @Environment(\.theme) var t

    var body: some View {
        HStack(spacing: 12) {
            HStack(spacing: 14) {
                Image(systemName: "waveform")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundColor(Theme.ink)
                    .frame(width: 64, height: 64)
                    .card(radius: 14, fill: Theme.cyan)
                VStack(alignment: .leading, spacing: 3) {
                    Text(model.trackName).font(.ui(22)).lineLimit(1)
                    Text(model.trackInfo).font(.ui(14, .medium)).foregroundColor(t.dim).lineLimit(1)
                }
                Spacer(minLength: 0)
                if model.loading { ProgressView() }
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .card()

            VStack(alignment: .leading) {
                HStack {
                    Text("TEMPO").font(.ui(12)).tracking(1.2).foregroundColor(t.dim)
                    Spacer()
                    Text("±\(model.tempoRange)").font(.ui(12)).foregroundColor(t.accentText)
                }
                Spacer(minLength: 0)
                Text(String(format: "%+.1f%%", model.tempoPercent))
                    .font(.mono(36)).lineLimit(1).minimumScaleFactor(0.6)
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .frame(width: 176).frame(maxHeight: .infinity)
            .card()

            VStack(spacing: 2) {
                Text("JOG").font(.ui(11)).tracking(1.1)
                Text(model.vinylMode ? "VINYL" : "CDJ").font(.ui(20))
                Text(model.touched ? "TOUCH" : " ").font(.ui(12, .semibold))
            }
            .foregroundColor(.white)
            .frame(width: 96).frame(maxHeight: .infinity)
            .card(fill: Theme.blue)

            VStack(alignment: .trailing) {
                HStack {
                    Text("REMAIN").font(.ui(12)).tracking(1.2).foregroundColor(t.dim)
                    Spacer()
                    Text(model.elapsedText).font(.mono(12)).foregroundColor(t.dim)
                }
                Spacer(minLength: 0)
                Text(model.remainText).font(.mono(34)).foregroundColor(t.remain).lineLimit(1)
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .frame(width: 230).frame(maxHeight: .infinity)
            .card()
        }
    }
}

// MARK: - Waveforms

struct WavePanel: View {
    @Environment(\.theme) var t

    var body: some View {
        VStack(spacing: 6) {
            ZoomWave()
                .frame(height: 220)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(t.line, lineWidth: 1.5))
            OverviewWave().frame(height: 52)
        }
        .panel()
    }
}

/// 8 seconds around the playhead, playhead at one third like the design.
struct ZoomWave: View {
    @EnvironmentObject var model: DeckModel
    @Environment(\.theme) var t

    var body: some View {
        let peaks = model.peaks
        let pos = model.positionFrames
        let rate = model.fileRate
        let cues = model.hotCues
        let cue = model.cuePoint
        let loopIn = model.loopIn, loopOut = model.loopOut, loopOn = model.loopOn
        let theme = t
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(theme.waveBg))
            guard !peaks.isEmpty, rate > 0 else { return }
            let perPoint = rate * 8 / Double(size.width)
            let head = size.width / 3
            let mid = size.height / 2
            let bin = DeckModel.peakBin

            if loopIn >= 0 && loopOut > loopIn {
                let x0 = head + CGFloat((loopIn - pos) / perPoint)
                let x1 = head + CGFloat((loopOut - pos) / perPoint)
                ctx.fill(Path(CGRect(x: x0, y: 0, width: x1 - x0, height: size.height)),
                         with: .color(Theme.lime.opacity(loopOn ? 0.45 : 0.2)))
            }

            var played = Path(), ahead = Path()
            var px: CGFloat = 0
            while px < size.width {
                let f0 = pos + Double(px - head) * perPoint
                let f1 = f0 + 2 * perPoint
                if f1 > 0 {
                    let b0 = max(0, Int(max(0, f0)) / bin)
                    let b1 = min(peaks.count, Int(f1) / bin + 1)
                    if b1 > b0 {
                        var m: Float = 0
                        for b in b0..<b1 { m = max(m, peaks[b]) }
                        let h = CGFloat(m) * (mid - 8)
                        let r = CGRect(x: px, y: mid - h, width: 1.6, height: max(1, h * 2))
                        if px < head { played.addRect(r) } else { ahead.addRect(r) }
                    }
                }
                px += 2
            }
            ctx.fill(played, with: .color(theme.waveDim))
            ctx.fill(ahead, with: .color(theme.waveInk))

            // Cue point and hot cues.
            let letters = Array("ABCDEFGH")
            var marks: [(Double, Color, String)] = [(cue, Theme.yellow, "CUE")]
            for (i, frame) in cues.enumerated() {
                if let frame { marks.append((frame, Theme.cueColors[i], String(letters[i]))) }
            }
            for (frame, color, label) in marks {
                let x = head + CGFloat((frame - pos) / perPoint)
                guard x >= -20 && x <= size.width else { continue }
                ctx.fill(Path(CGRect(x: x - 1, y: 0, width: 2, height: size.height)), with: .color(color))
                ctx.fill(Path(roundedRect: CGRect(x: x, y: size.height - 22, width: label.count > 1 ? 34 : 18, height: 18),
                              cornerRadius: 4), with: .color(color))
                ctx.draw(Text(label).font(.ui(11)).foregroundColor(Theme.ink),
                         at: CGPoint(x: x + (label.count > 1 ? 17 : 9), y: size.height - 13))
            }

            // Playhead.
            ctx.fill(Path(CGRect(x: head - 1.5, y: 0, width: 3, height: size.height)), with: .color(Theme.orange))
            var arrow = Path()
            arrow.move(to: CGPoint(x: head - 7, y: 0))
            arrow.addLine(to: CGPoint(x: head + 7, y: 0))
            arrow.addLine(to: CGPoint(x: head, y: 10))
            arrow.closeSubpath()
            ctx.fill(arrow, with: .color(Theme.orange))
        }
    }
}

/// Whole track; tap or drag to jump.
struct OverviewWave: View {
    @EnvironmentObject var model: DeckModel
    @Environment(\.theme) var t

    var body: some View {
        let bars = model.overview
        let progress = model.totalFrames > 0 ? model.positionFrames / model.totalFrames : 0
        let theme = t
        GeometryReader { geo in
            Canvas { ctx, size in
                guard !bars.isEmpty else {
                    ctx.fill(Path(CGRect(x: 0, y: size.height / 2 - 1, width: size.width, height: 2)),
                             with: .color(theme.waveDim))
                    return
                }
                let w = size.width / CGFloat(bars.count)
                let mid = size.height / 2
                let playedX = size.width * CGFloat(progress)
                var played = Path(), ahead = Path()
                for (i, v) in bars.enumerated() {
                    let h = max(1, CGFloat(v) * (mid - 2))
                    let r = CGRect(x: CGFloat(i) * w, y: mid - h, width: max(1, w - 0.5), height: h * 2)
                    if r.minX < playedX { played.addRect(r) } else { ahead.addRect(r) }
                }
                ctx.fill(played, with: .color(theme.waveDim))
                ctx.fill(ahead, with: .color(theme.waveInk))
                ctx.fill(Path(CGRect(x: playedX - 1, y: 0, width: 2, height: size.height)), with: .color(Theme.orange))
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                model.seek(fraction: Double(value.location.x / geo.size.width))
            })
        }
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
        let whiteText = Theme.cueWhiteText.contains(index)
        Button { model.hotCue(index) } label: {
            HStack(spacing: 8) {
                if frame == nil { Image(systemName: "plus").font(.system(size: 15, weight: .bold)) }
                Text(letter).font(.ui(22))
                if let frame { Text(model.clock(frame / model.fileRate, tenths: false)).font(.mono(13)) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundColor(frame == nil ? t.dim : (whiteText ? .white : Theme.ink))
            .background(RoundedRectangle(cornerRadius: 14).fill(frame == nil ? Color.clear : Theme.cueColors[index]))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(
                frame == nil ? t.dim.opacity(0.6) : t.line,
                style: StrokeStyle(lineWidth: 1.5, dash: frame == nil ? [5, 4] : [])))
        }
        .buttonStyle(.plain)
        .contextMenu {
            if frame != nil {
                Button(role: .destructive) { model.clearHotCue(index) } label: { Text("Удалить метку \(letter)") }
            }
        }
    }
}

// MARK: - Bottom panels

struct LoopPanel: View {
    @EnvironmentObject var model: DeckModel
    @Environment(\.theme) var t

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                PadButton(title: "IN", on: model.loopIn >= 0 && !model.loopOn) { model.tap(.loopIn) }
                PadButton(title: "OUT") { model.tap(.loopOut) }
                PadButton(title: model.loopOn ? "EXIT" : "RELOOP", on: model.loopOn) { model.tap(.reloop) }
            }
            HStack(spacing: 6) {
                PadButton(title: "− 4 s") { model.jump(seconds: -4) }
                Text("JUMP").font(.ui(13)).tracking(0.8).foregroundColor(t.dim).frame(maxWidth: .infinity)
                PadButton(title: "+ 4 s") { model.jump(seconds: 4) }
            }
            HStack(spacing: 6) {
                PadButton(title: model.vinylMode ? "JOG: VINYL" : "JOG: CDJ", on: model.vinylMode, onColor: Theme.cyan) {
                    model.tap(.jogMode)
                }
                PadButton(title: "REV", on: model.reverse, onColor: Theme.orange) { model.tap(.direction) }
            }
            HStack(spacing: 6) {
                PadButton(title: "CUE", onColor: Theme.yellow) { model.tap(.cue) }
                PadButton(title: model.playing ? "PAUSE" : "PLAY", on: model.playing, onColor: Theme.orange) {
                    model.tap(.play)
                }
            }
        }
        .panel()
    }
}

struct TempoPanel: View {
    @EnvironmentObject var model: DeckModel
    @Environment(\.theme) var t

    var body: some View {
        VStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("TEMPO").font(.ui(12)).tracking(1.2).foregroundColor(t.dim)
                Spacer()
                Text(String(format: "%+.2f%%", model.tempoPercent)).font(.mono(22))
            }
            GeometryReader { geo in
                let x = geo.size.width * CGFloat(model.tempoRaw)
                ZStack(alignment: .leading) {
                    t.inset
                    Theme.orange.frame(width: x)
                    Text("CDJ PITCH").font(.ui(13)).tracking(0.8).foregroundColor(Theme.ink).padding(.leading, 12)
                    t.line.frame(width: 4).offset(x: x - 2)
                }
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(t.line, lineWidth: 1.5))
            }
            .frame(height: 48)
            HStack(spacing: 4) {
                ForEach([6, 10, 16], id: \.self) { range in
                    Button { model.setRange(range) } label: {
                        Text("±\(range)")
                            .font(.ui(14))
                            .frame(maxWidth: .infinity, minHeight: 39)
                            .foregroundColor(model.tempoRange == range ? Theme.ink : t.text)
                            .background(RoundedRectangle(cornerRadius: 10)
                                .fill(model.tempoRange == range ? Theme.orange : Color.clear))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .card(radius: 14, fill: t.inset)
            PadButton(title: "MASTER TEMPO · скоро", enabled: false) {}
        }
        .panel()
    }
}

struct CDJPanel: View {
    @EnvironmentObject var model: DeckModel
    @Environment(\.theme) var t
    @Binding var themeChoice: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Circle().fill(model.devices.isEmpty ? Color.gray : Theme.green).frame(width: 10, height: 10)
                Text(model.devices.first ?? "CDJ не подключён").font(.ui(14)).lineLimit(1)
            }
            Text("MIDI  " + model.lastMIDI).font(.mono(13)).foregroundColor(t.dim)
            Text(String(format: "ДЖОГ  %.1f", model.jogNormal)).font(.ui(12)).tracking(1).foregroundColor(t.dim)
            Slider(value: $model.jogNormal, in: 2...20).tint(Theme.orange)
            Picker("Тема", selection: $themeChoice) {
                Text("Авто").tag(0)
                Text("Светлая").tag(1)
                Text("Тёмная").tag(2)
            }
            .pickerStyle(.segmented)
            if let error = model.error {
                Text(error).font(.ui(12, .medium)).foregroundColor(.red).lineLimit(2)
            }
        }
        .panel()
    }
}
