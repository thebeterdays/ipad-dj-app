import Accelerate
import AVFoundation
import SwiftUI
import UIKit

/// Connects the CDJ, the audio engine and the screen.
final class DeckModel: ObservableObject {
    /// Track frames per waveform peak.
    static let peakBin = 256

    // Track.
    @Published var trackName = "Нет трека"
    @Published var trackInfo = "LIBRARY слева: загрузить трек"
    @Published var peaks: [Float] = []        // one per peakBin frames, 0...1
    @Published var overview: [Float] = []     // whole track in 600 bars
    @Published var fileRate = 44_100.0
    @Published var totalFrames = 0.0
    @Published var loading = false

    // Playback, refreshed 30 times a second.
    @Published var positionFrames = 0.0
    @Published var elapsedText = "00:00.0"
    @Published var remainText = "−00:00.0"
    @Published var tempoPercent = 0.0
    @Published var tempoRaw = 0.5               // slider position 0...1
    @Published var tempoRange = 10
    @Published var playing = false
    @Published var vinylMode = true
    @Published var reverse = false
    @Published var touched = false
    @Published var loopOn = false
    @Published var loopIn = -1.0
    @Published var loopOut = -1.0
    @Published var cuePoint = 0.0
    @Published var hotCues: [Double?] = Array(repeating: nil, count: 8)

    // CDJ.
    @Published var devices: [String] = []
    @Published var lastMIDI = "—"
    @Published var error: String?
    @Published var jogNormal = 6.0 { didSet { core.jogNormal = jogNormal } }

    let core = DeckCore()
    private let engine = AVAudioEngine()
    private let midi = MIDIInput()
    private var previewing = false
    private var started = false
    private var timer: Timer?

    func start() {
        guard !started else { return }
        started = true
        UIApplication.shared.isIdleTimerDisabled = true   // no screen lock while playing
        startAudio()

        midi.onSourcesChanged = { [weak self] names in self?.devices = names }
        midi.onMessage = { [weak self] status, d1, d2 in self?.receive(status, d1, d2) }
        midi.start()

        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            self?.refresh()
        }
    }

    // MARK: Audio

    private func startAudio() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback)
            try session.setPreferredIOBufferDuration(0.005)
            try session.setActive(true)
        } catch {
            self.error = "Аудиосессия: \(error.localizedDescription)"
        }
        let outRate = engine.outputNode.outputFormat(forBus: 0).sampleRate
        guard outRate > 0, let format = AVAudioFormat(standardFormatWithSampleRate: outRate, channels: 2) else {
            error = "Нет аудиовыхода"
            return
        }
        let core = self.core
        let node = AVAudioSourceNode(format: format) { _, _, frameCount, bufferList -> OSStatus in
            let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
            guard buffers.count >= 2,
                  let l = buffers[0].mData?.assumingMemoryBound(to: Float.self),
                  let r = buffers[1].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            core.render(frameCount: Int(frameCount), outRate: outRate, l: l, r: r)
            return noErr
        }
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        do { try engine.start() } catch { self.error = "Звук не запустился: \(error.localizedDescription)" }
    }

    // MARK: CDJ

    /// CoreMIDI thread: jog, slider and knob go straight to the audio state;
    /// buttons are handled on the main thread.
    private func receive(_ status: UInt8, _ d1: UInt8, _ d2: UInt8) {
        let event = CDJ850.decode(status: status, d1: d1, d2: d2)
        switch event {
        case .jog(let v): core.jog(v, edge: false)
        case .jogEdge(let v): core.jog(v, edge: true)
        case .button(.jogTouch, let down): core.touch(down)
        case .tempo(let v): core.tempoValue = v; core.updateTempo()
        case .vinylSpeed(let v): core.vinylSpeed(v)
        default: break
        }
        let text = String(format: "%02X %02X %02X", status, d1, d2)
        DispatchQueue.main.async {
            self.lastMIDI = text
            if case .button(let button, let down) = event { self.press(button, down) }
        }
    }

    /// A tap on screen acts like pressing and releasing the CDJ button.
    func tap(_ button: CDJButton) {
        press(button, true)
        press(button, false)
    }

    private func press(_ button: CDJButton, _ down: Bool) {
        let c = core
        switch button {
        case .play where down:
            if previewing { previewing = false } else { c.playing.toggle() }
        case .cue:
            if down {
                if c.playing {                                   // back to the cue point
                    c.playing = false; c.motor = 0; c.position = cuePoint
                } else if abs(c.position - cuePoint) < c.fileRate * 0.05 {
                    previewing = true; c.playing = true; c.motor = 1   // hold to preview
                } else {
                    cuePoint = c.position                        // set a new cue point
                }
            } else if previewing {
                previewing = false; c.playing = false; c.motor = 0; c.position = cuePoint
            }
        case .searchFwd: c.search = down ? 4 : 0
        case .searchBack: c.search = down ? -4 : 0
        case .trackPrev where down: c.position = 0
        case .loopIn where down: c.loopIn = c.position
        case .loopOut where down:
            if c.loopIn >= 0 && c.position > c.loopIn { c.loopOut = c.position; c.loopOn = true }
        case .reloop where down:
            if c.loopOn { c.loopOn = false }
            else if c.loopIn >= 0 && c.loopOut > c.loopIn { c.loopOn = true; c.position = c.loopIn }
        case .direction where down: c.reverse.toggle()
        case .jogMode where down: c.vinylMode.toggle(); c.touched = false
        case .tempoRange where down: setRange([6: 10, 10: 16, 16: 6][c.tempoRange] ?? 10)
        default: break
        }
        refresh()
    }

    func setRange(_ range: Int) {
        core.tempoRange = range
        core.updateTempo()
        refresh()
    }

    func jump(seconds: Double) {
        guard core.frames > 0 else { return }
        core.position = min(max(0, core.position + seconds * core.fileRate), Double(core.frames - 1))
    }

    func seek(fraction: Double) {
        guard core.frames > 0 else { return }
        core.position = min(max(0, fraction), 1) * Double(core.frames - 1)
    }

    /// Empty pad: store the current position. Set pad: jump there.
    func hotCue(_ index: Int) {
        guard core.frames > 0 else { return }
        if let frame = hotCues[index] { core.position = frame } else { hotCues[index] = core.position }
    }

    func clearHotCue(_ index: Int) { hotCues[index] = nil }

    // MARK: Track

    func load(url: URL) {
        loading = true
        DispatchQueue.global(qos: .userInitiated).async {
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            do {
                let file = try AVAudioFile(forReading: url)
                let format = file.processingFormat
                guard file.length > 1,
                      let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(file.length))
                else { throw CocoaError(.fileReadCorruptFile) }
                try file.read(into: buffer)
                guard let data = buffer.floatChannelData else { throw CocoaError(.fileReadCorruptFile) }
                let n = Int(buffer.frameLength)
                let left = UnsafeMutablePointer<Float>.allocate(capacity: n)
                left.initialize(from: data[0], count: n)
                var right = left
                if format.channelCount > 1 {
                    right = UnsafeMutablePointer<Float>.allocate(capacity: n)
                    right.initialize(from: data[1], count: n)
                }
                let (peaks, overview) = Self.waveform(left, n)
                let track = Track(left: left, right: right, frames: n, rate: format.sampleRate,
                                  name: url.deletingPathExtension().lastPathComponent,
                                  kind: url.pathExtension.uppercased(), peaks: peaks, overview: overview)
                DispatchQueue.main.async { self.install(track) }
            } catch {
                DispatchQueue.main.async {
                    self.loading = false
                    self.error = "Не открылся файл: \(error.localizedDescription)"
                }
            }
        }
    }

    private struct Track {
        let left: UnsafeMutablePointer<Float>
        let right: UnsafeMutablePointer<Float>
        let frames: Int
        let rate: Double
        let name: String
        let kind: String
        let peaks: [Float]
        let overview: [Float]
    }

    private static func waveform(_ samples: UnsafeMutablePointer<Float>, _ n: Int) -> ([Float], [Float]) {
        let bin = peakBin
        let count = (n + bin - 1) / bin
        var peaks = [Float](repeating: 0, count: count)
        for b in 0..<count {
            let start = b * bin
            var m: Float = 0
            vDSP_maxmgv(samples + start, 1, &m, vDSP_Length(min(bin, n - start)))
            peaks[b] = m
        }
        let top = peaks.max() ?? 0
        if top > 0 { for i in peaks.indices { peaks[i] /= top } }

        let bars = 600
        var overview = [Float](repeating: 0, count: bars)
        for i in 0..<bars {
            let s = i * count / bars
            let e = max(s + 1, min(count, (i + 1) * count / bars))
            var m: Float = 0
            for b in s..<e { m = max(m, peaks[b]) }
            overview[i] = m
        }
        return (peaks, overview)
    }

    private func install(_ track: Track) {
        let c = core
        let oldLeft = c.left, oldRight = c.right
        c.playing = false; c.motor = 0
        c.frames = 0                                   // audio thread goes silent first
        c.left = track.left; c.right = track.right; c.fileRate = track.rate
        c.position = 0; c.loopIn = -1; c.loopOut = -1; c.loopOn = false
        c.frames = track.frames
        cuePoint = 0; previewing = false
        hotCues = Array(repeating: nil, count: 8)
        trackName = track.name
        fileRate = track.rate
        totalFrames = Double(track.frames)
        trackInfo = "\(track.kind) · \(Int(track.rate)) Hz · \(clock(Double(track.frames) / track.rate, tenths: false))"
        peaks = track.peaks
        overview = track.overview
        loading = false; error = nil
        // Free the old track once the audio thread can no longer be reading it.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            if let oldRight, oldRight != oldLeft { oldRight.deallocate() }
            oldLeft?.deallocate()
        }
    }

    // MARK: Screen

    /// Publishes only what changed, so the screen redraws as little as possible.
    private func refresh() {
        let c = core
        update(\.tempoPercent, (c.tempo - 1) * 100)
        update(\.tempoRaw, Double(c.tempoValue) / 127)
        update(\.tempoRange, c.tempoRange)
        update(\.playing, c.playing)
        update(\.vinylMode, c.vinylMode)
        update(\.reverse, c.reverse)
        update(\.touched, c.touched)
        update(\.loopOn, c.loopOn)
        update(\.loopIn, c.loopIn)
        update(\.loopOut, c.loopOut)
        guard c.frames > 0 else { return }
        update(\.positionFrames, c.position)
        let elapsed = c.position / c.fileRate
        update(\.elapsedText, clock(elapsed))
        update(\.remainText, "−" + clock(Double(c.frames) / c.fileRate - elapsed))
    }

    private func update<T: Equatable>(_ key: ReferenceWritableKeyPath<DeckModel, T>, _ value: T) {
        if self[keyPath: key] != value { self[keyPath: key] = value }
    }

    func clock(_ seconds: Double, tenths: Bool = true) -> String {
        let s = max(0, seconds)
        return tenths
            ? String(format: "%02d:%04.1f", Int(s) / 60, s.truncatingRemainder(dividingBy: 60))
            : String(format: "%d:%02d", Int(s) / 60, Int(s) % 60)
    }
}
