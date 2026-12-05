import SwiftUI

/// Zoomed waveform: a few seconds around the playhead, which sits a third in.
/// Colours follow the energy of three bands, the way Rekordbox draws it:
/// bass warm, mids green, highs cold.
struct ZoomWave: View {
    @EnvironmentObject var model: DeckModel
    @Environment(\.theme) var t
    let seconds: Double

    var body: some View {
        let peaks = model.peaks
        let low = model.lowPeaks, mid = model.midPeaks, high = model.highPeaks
        let pos = model.positionFrames
        let rate = model.fileRate
        let cues = model.hotCues
        let cue = model.cuePoint
        let loopIn = model.loopIn, loopOut = model.loopOut, loopOn = model.loopOn
        let beatFrames = model.beatFrames, firstBeat = model.firstBeat
        let theme = t
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(theme.waveBg))
            guard !peaks.isEmpty, rate > 0 else { return }
            let perPoint = rate * seconds / Double(size.width)
            let head = size.width / 3
            let mid2 = size.height / 2
            let bin = TrackLoader.peakBin
            let colored = low.count == peaks.count && mid.count == peaks.count && high.count == peaks.count

            // Loop region.
            if loopIn >= 0 && loopOut > loopIn {
                let x0 = head + CGFloat((loopIn - pos) / perPoint)
                let x1 = head + CGFloat((loopOut - pos) / perPoint)
                ctx.fill(Path(CGRect(x: x0, y: 0, width: x1 - x0, height: size.height)),
                         with: .color(Theme.lime.opacity(loopOn ? 0.35 : 0.15)))
            }

            // Beat grid.
            if beatFrames > 1 {
                let fromFrame = pos - Double(head) * perPoint
                let toFrame = pos + Double(size.width - head) * perPoint
                var index = Int(floor((fromFrame - firstBeat) / beatFrames))
                var beats = Path(), bars = Path()
                while true {
                    let frame = firstBeat + Double(index) * beatFrames
                    if frame > toFrame { break }
                    if frame >= 0 {
                        let x = head + CGFloat((frame - pos) / perPoint)
                        let isBar = index % 4 == 0
                        let rect = CGRect(x: x, y: isBar ? 0 : size.height * 0.12,
                                          width: isBar ? 1.5 : 1,
                                          height: isBar ? size.height : size.height * 0.76)
                        if isBar { bars.addRect(rect) } else { beats.addRect(rect) }
                    }
                    index += 1
                }
                ctx.fill(beats, with: .color(theme.waveDim.opacity(0.35)))
                ctx.fill(bars, with: .color(theme.waveDim.opacity(0.65)))
            }

            // Waveform, three bands stacked so the colour shows what is loud.
            var pastHigh = Path(), pastMid = Path(), pastLow = Path()
            var nextHigh = Path(), nextMid = Path(), nextLow = Path()
            var px: CGFloat = 0
            let slice: CGFloat = 2
            while px < size.width {
                let f0 = pos + Double(px - head) * perPoint
                let f1 = f0 + Double(slice) * perPoint
                if f1 > 0 {
                    let b0 = max(0, Int(max(0, f0)) / bin)
                    let b1 = min(peaks.count, Int(max(0, f1)) / bin + 1)
                    if b1 > b0 {
                        var total: Float = 0, l: Float = 0, m: Float = 0, h: Float = 0
                        for b in b0..<b1 {
                            total = max(total, peaks[b])
                            if colored {
                                l = max(l, low[b]); m = max(m, mid[b]); h = max(h, high[b])
                            }
                        }
                        let full = CGFloat(total) * (mid2 - 6)
                        let past = px < head
                        let sum = max(0.0001, l + m + h)
                        let hLow = full * CGFloat(l / sum)
                        let hMid = full * CGFloat((l + m) / sum)
                        if past {
                            add(&pastHigh, px, slice, mid2, full)
                            if colored {
                                add(&pastMid, px, slice, mid2, hMid)
                                add(&pastLow, px, slice, mid2, hLow)
                            }
                        } else {
                            add(&nextHigh, px, slice, mid2, full)
                            if colored {
                                add(&nextMid, px, slice, mid2, hMid)
                                add(&nextLow, px, slice, mid2, hLow)
                            }
                        }
                    }
                }
                px += slice
            }
            let dim = 0.3
            ctx.fill(pastHigh, with: .color(colored ? Theme.bandHigh.opacity(dim) : theme.waveDim))
            ctx.fill(pastMid, with: .color(colored ? Theme.bandMid.opacity(dim) : theme.waveDim))
            ctx.fill(pastLow, with: .color(colored ? Theme.bandLow.opacity(dim) : theme.waveDim))
            ctx.fill(nextHigh, with: .color(colored ? Theme.bandHigh : theme.waveInk))
            ctx.fill(nextMid, with: .color(colored ? Theme.bandMid : theme.waveInk))
            ctx.fill(nextLow, with: .color(colored ? Theme.bandLow : theme.waveInk))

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
                ctx.fill(Path(roundedRect: CGRect(x: x, y: size.height - 22,
                                                  width: label.count > 1 ? 34 : 18, height: 18),
                              cornerRadius: 4), with: .color(color))
                ctx.draw(Text(label).font(.ui(11)).foregroundColor(Theme.ink),
                         at: CGPoint(x: x + (label.count > 1 ? 17 : 9), y: size.height - 13))
            }

            // Playhead.
            ctx.fill(Path(CGRect(x: head - 1.5, y: 0, width: 3, height: size.height)),
                     with: .color(Theme.orange))
            var arrow = Path()
            arrow.move(to: CGPoint(x: head - 7, y: 0))
            arrow.addLine(to: CGPoint(x: head + 7, y: 0))
            arrow.addLine(to: CGPoint(x: head, y: 10))
            arrow.closeSubpath()
            ctx.fill(arrow, with: .color(Theme.orange))
        }
    }

    private func add(_ path: inout Path, _ x: CGFloat, _ width: CGFloat, _ middle: CGFloat, _ height: CGFloat) {
        let h = max(1, height)
        path.addRect(CGRect(x: x, y: middle - h, width: width - 0.4, height: h * 2))
    }
}

/// The whole track in one strip. Tap or drag to jump.
struct OverviewWave: View {
    @EnvironmentObject var model: DeckModel
    @Environment(\.theme) var t

    var body: some View {
        let bars = model.overview
        let lows = model.overviewLow, highs = model.overviewHigh
        let total = model.totalFrames
        let progress = total > 0 ? model.positionFrames / total : 0
        let cues = model.hotCues
        let loopIn = model.loopIn, loopOut = model.loopOut
        let theme = t
        GeometryReader { geo in
            Canvas { ctx, size in
                guard !bars.isEmpty else {
                    ctx.fill(Path(CGRect(x: 0, y: size.height / 2 - 1, width: size.width, height: 2)),
                             with: .color(theme.waveDim))
                    return
                }
                let w = size.width / CGFloat(bars.count)
                let middle = size.height / 2
                let playedX = size.width * CGFloat(progress)
                let colored = lows.count == bars.count && highs.count == bars.count

                if loopIn >= 0 && loopOut > loopIn && total > 0 {
                    let x0 = size.width * CGFloat(loopIn / total)
                    let x1 = size.width * CGFloat(loopOut / total)
                    ctx.fill(Path(CGRect(x: x0, y: 0, width: max(1, x1 - x0), height: size.height)),
                             with: .color(Theme.lime.opacity(0.3)))
                }

                var pastPath = Path(), nextPath = Path(), lowPath = Path(), highPath = Path()
                for (i, v) in bars.enumerated() {
                    let h = max(1, CGFloat(v) * (middle - 2))
                    let r = CGRect(x: CGFloat(i) * w, y: middle - h, width: max(1, w - 0.4), height: h * 2)
                    if r.minX < playedX { pastPath.addRect(r) } else { nextPath.addRect(r) }
                    if colored, r.minX >= playedX {
                        let hl = max(0.5, CGFloat(lows[i]) * (middle - 2))
                        lowPath.addRect(CGRect(x: r.minX, y: middle - hl, width: r.width, height: hl * 2))
                        let hh = max(0.5, CGFloat(highs[i]) * (middle - 2) * 0.5)
                        highPath.addRect(CGRect(x: r.minX, y: middle - h, width: r.width, height: hh))
                    }
                }
                ctx.fill(pastPath, with: .color(theme.waveDim))
                ctx.fill(nextPath, with: .color(colored ? Theme.bandHigh.opacity(0.8) : theme.waveInk))
                ctx.fill(lowPath, with: .color(Theme.bandLow))

                // Hot cue ticks.
                if total > 0 {
                    for (i, frame) in cues.enumerated() {
                        guard let frame else { continue }
                        let x = size.width * CGFloat(frame / total)
                        ctx.fill(Path(CGRect(x: x - 1, y: 0, width: 2, height: 6)),
                                 with: .color(Theme.cueColors[i]))
                    }
                }
                ctx.fill(Path(CGRect(x: playedX - 1, y: 0, width: 2, height: size.height)),
                         with: .color(Theme.orange))
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                model.seek(fraction: Double(value.location.x / geo.size.width))
            })
        }
    }
}
