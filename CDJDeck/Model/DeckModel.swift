import AVFoundation
import Combine
import Foundation
import SwiftUI
import UIKit

/// Which screen the sidebar shows.
enum Screen: Int, CaseIterable, Identifiable {
    case player, library, effects, setup
    var id: Int { rawValue }

    var title: String {
        switch self {
        case .player: return "ПЛЕЕР"
        case .library: return "МУЗЫКА"
        case .effects: return "ЭФФЕКТЫ"
        case .setup: return "НАСТРОЙКИ"
        }
    }

    var icon: String {
        switch self {
        case .player: return "play.fill"
        case .library: return "music.note.list"
        case .effects: return "slider.horizontal.3"
        case .setup: return "gearshape"
        }
    }
}

/// Connects the CDJ, the audio engine and the screen.
final class DeckModel: ObservableObject {
    // MARK: Screen state

    @Published var screen: Screen = .player

    // Track.
    @Published var trackTitle = "Нет трека"
    @Published var trackArtist = ""
    @Published var trackFormat = "МУЗЫКА слева: выбрать трек"
    @Published var cover: UIImage?
    /// Куда идёт звук и на какой частоте — видно в настройках.
    @Published var audioRoute = "—"
    /// Почему звук пересобирали в последний раз.
    @Published var audioNote = ""
    @Published var peaks: [Float] = []
    @Published var lowPeaks: [Float] = []
    @Published var midPeaks: [Float] = []
    @Published var highPeaks: [Float] = []
    @Published var overview: [Float] = []
    @Published var waveToken = 0                // меняется только при смене трека
    @Published var overviewLow: [Float] = []
    @Published var overviewHigh: [Float] = []
    @Published var fileRate = 44_100.0
    @Published var totalFrames = 0.0
    @Published var loading = false
    /// Что именно читается: экран загрузки без названия выглядит как зависание.
    @Published var loadingTitle = ""
    @Published var loadingNote = ""
    @Published var bpm = 0.0
    @Published var bpmConfidence = 0.0
    @Published var beatFrames = 0.0
    @Published var firstBeat = 0.0

    // Playback, refreshed 30 times a second.
    @Published var positionFrames = 0.0
    @Published var elapsedText = "00:00.0"
    @Published var remainText = "-00:00.0"
    @Published var beatText = "--"
    @Published var playedBPMText = "---"
    @Published var showRemain = true
    @Published var tempoPercent = 0.0
    @Published var tempoRaw = 0.5
    @Published var tempoRange = 10
    @Published var playing = false
    @Published var reverse = false
    @Published var touched = false
    @Published var jogVinyl = true
    @Published var slip = false
    @Published var quantize = true
    @Published var masterTempo = false
    @Published var loopOn = false
    @Published var loopIn = -1.0
    @Published var loopOut = -1.0
    @Published var loopBeats = 0.0
    @Published var cuePoint = 0.0
    @Published var hotCues: [Double?] = Array(repeating: nil, count: 8)
    @Published var level = 0.0

    // Sound chain.
    @Published var fxKind: FXKind = .echo
    @Published var fxOn = false
    @Published var fxDepth = 0.5
    @Published var fxMix = 0.9
    @Published var fxBand: FXBand = .all
    @Published var fxBeats = 1.0
    @Published var fxMeter = 0.0
    @Published var filter = 0.0
    @Published var colorKind: ColorFX = .filter
    @Published var filterLatched = false        // палец отпущен, а фильтр остался
    @Published var fxLatched = false
    @Published var lowGain = 1.0
    @Published var midGain = 1.0
    @Published var highGain = 1.0
    @Published var trim = 1.0

    // CDJ.
    @Published var devices: [String] = []
    @Published var lastMIDI = "—"
    @Published var midiLog: [String] = []
    @Published var touchReported = false        // raw sensor state, for the setup screen
    @Published var vinylRamp = 0.0              // VINYL SPEED ADJUST, секунды
    @Published var error: String?

    // Library queue, so the CDJ's knob can browse what the screen shows.
    @Published var queue: [LibraryTrack] = []
    @Published var queueIndex = 0

    // The file and folder pickers live at the root; any screen can open them.
    @Published var fxPadOpen = false            // большой пад поверх плеера
    @Published var pickingFile = false
    @Published var pickingFolder = false

    let core = DeckCore()
    let settings: Settings
    let library = MusicLibrary()
    let network = NetworkLibrary()

    private let engine = AVAudioEngine()
    private let timePitch = AVAudioUnitTimePitch()
    private let midi = MIDIInput()
    private var source: AVAudioSourceNode?
    private var previewing = false
    private var started = false
    private var loadSerial = 0
    private var watchers: [NSObjectProtocol] = []
    private var reviveAt = Date.distantPast
    private var timer: Timer?
    private var current: TrackData?
    private var tapTimes: [Double] = []
    private var bag: Set<AnyCancellable> = []

    init(settings: Settings) {
        self.settings = settings
        apply()
        settings.objectWillChange
            .sink { [weak self] _ in DispatchQueue.main.async { self?.apply() } }
            .store(in: &bag)
    }

    /// Pushes the setup screen's values into the engine.
    func apply() {
        let c = core
        let newMode = JogMode(rawValue: settings.jogMode) ?? .vinyl
        if newMode != c.jogMode { c.touched = false; c.scratch = 0 }
        c.jogMode = newMode
        c.touchInverted = settings.touchInverted
        c.jogNormal = settings.jogNormal
        c.bendStrength = settings.bendStrength
        c.quantize = settings.quantize
        c.fallbackBPM = settings.fallbackBPM
        if c.tempoRange != settings.tempoRange {
            c.tempoRange = settings.tempoRange
            c.updateTempo()
        }
        timePitch.bypass = !settings.masterTempo
        UIApplication.shared.isIdleTimerDisabled = settings.keepAwake
        jogVinyl = c.jogMode == .vinyl
        quantize = c.quantize
        masterTempo = settings.masterTempo
        updateMasterTempo()
    }

    func start() {
        guard !started else { return }
        started = true
        startAudio()

        midi.onSourcesChanged = { [weak self] names in self?.devices = names }
        midi.onMessage = { [weak self] status, d1, d2 in self?.receive(status, d1, d2) }
        midi.start()

        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            self?.refresh()
        }
    }

    deinit {
        watchers.forEach { NotificationCenter.default.removeObserver($0) }
    }

    // MARK: Audio

    private func startAudio() {
        configureSession()
        buildGraph()
        watchAudio()
    }

    private func configureSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default)
            try session.setPreferredIOBufferDuration(settings.bufferMillis / 1000)
            try session.setActive(true)
        } catch {
            self.error = "Аудиосессия: \(error.localizedDescription)"
        }
        audioRoute = session.currentRoute.outputs.first.map {
            "\($0.portName) · \(Int(session.sampleRate)) Гц"
        } ?? "выход не найден"
    }

    /// Собирает граф заново под текущий выход.
    ///
    /// Наушники в разъёме меняют и сам выход, и частоту дискретизации. Граф,
    /// собранный под старую, после этого молчит — ровно поэтому приходилось
    /// передёргивать разъём, чтобы звук появился. Теперь пересобираем сами, на
    /// каждую смену выхода, перерыв и перезапуск звука системой.
    private func buildGraph() {
        if engine.isRunning { engine.stop() }
        if let old = source {
            engine.detach(old)
            source = nil
        }
        if timePitch.engine != nil { engine.detach(timePitch) }

        let outRate = engine.outputNode.outputFormat(forBus: 0).sampleRate
        guard outRate > 0, let format = AVAudioFormat(standardFormatWithSampleRate: outRate, channels: 2) else {
            error = "Нет аудиовыхода"
            return
        }
        core.fx.prepare(rate: outRate)

        let c = core
        let node = AVAudioSourceNode(format: format) { _, _, frameCount, bufferList -> OSStatus in
            let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
            guard buffers.count >= 2,
                  let l = buffers[0].mData?.assumingMemoryBound(to: Float.self),
                  let r = buffers[1].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            c.render(frameCount: Int(frameCount), outRate: outRate, l: l, r: r)
            return noErr
        }
        source = node
        engine.attach(node)
        engine.attach(timePitch)
        timePitch.bypass = !settings.masterTempo
        engine.connect(node, to: timePitch, format: format)
        engine.connect(timePitch, to: engine.mainMixerNode, format: format)
        engine.prepare()
        do {
            try engine.start()
            if error?.hasPrefix("Звук") == true || error?.hasPrefix("Нет аудио") == true { error = nil }
        } catch {
            self.error = "Звук не запустился: \(error.localizedDescription)"
        }
    }

    /// Пересобрать звук, сохранив место в треке и то, играла ли дека.
    func restartAudio(_ why: String) {
        let wasPlaying = core.playing
        core.playing = false
        configureSession()
        buildGraph()
        core.playing = wasPlaying
        audioNote = why
        reviveAt = Date()
    }

    private func watchAudio() {
        let center = NotificationCenter.default
        let session = AVAudioSession.sharedInstance()

        watchers.append(center.addObserver(forName: .AVAudioEngineConfigurationChange,
                                          object: engine, queue: .main) { [weak self] _ in
            self?.restartAudio("движок перенастроился")
        })
        watchers.append(center.addObserver(forName: AVAudioSession.routeChangeNotification,
                                          object: session, queue: .main) { [weak self] note in
            let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt ?? 0
            let reason = AVAudioSession.RouteChangeReason(rawValue: raw) ?? .unknown
            switch reason {
            case .newDeviceAvailable: self?.restartAudio("подключили выход")
            case .oldDeviceUnavailable: self?.restartAudio("выход отключили")
            case .override, .categoryChange, .routeConfigurationChange: self?.restartAudio("выход сменился")
            default: self?.restartAudio("выход сменился")
            }
        })
        watchers.append(center.addObserver(forName: AVAudioSession.interruptionNotification,
                                          object: session, queue: .main) { [weak self] note in
            let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt ?? 0
            guard AVAudioSession.InterruptionType(rawValue: raw) == .ended else { return }
            self?.restartAudio("после перерыва")
        })
        watchers.append(center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification,
                                          object: nil, queue: .main) { [weak self] _ in
            self?.restartAudio("система перезапустила звук")
        })
    }

    /// MASTER TEMPO: the pitch is pulled back by exactly what the tempo
    /// slider added, so the key stays put.
    private func updateMasterTempo() {
        guard settings.masterTempo else { timePitch.pitch = 0; return }
        let rate = max(0.1, core.tempo)
        timePitch.pitch = Float(-1200 * log2(rate))
    }

    // MARK: CDJ

    /// CoreMIDI thread: the platter, slider and knob go straight into the
    /// audio state; buttons are handled on the main thread.
    private func receive(_ status: UInt8, _ d1: UInt8, _ d2: UInt8) {
        let event = CDJ850.decode(status: status, d1: d1, d2: d2)
        switch event {
        case .jog(let v): core.jog(v, edge: false)
        case .jogEdge(let v): core.jog(v, edge: true)
        case .button(.jogTouch, let down): core.touch(down)
        case .tempo(let v):
            core.tempoValue = v
            core.updateTempo()
        case .vinylSpeed(let v): core.vinylSpeed(v)
        default: break
        }
        let line = CDJ850.describe(event, status: status, d1: d1, d2: d2)
        DispatchQueue.main.async {
            self.lastMIDI = line
            self.midiLog.insert(line, at: 0)
            if self.midiLog.count > 60 { self.midiLog.removeLast() }
            if case .button(.jogTouch, let down) = event { self.touchReported = down }
            if case .button(let button, let down) = event { self.press(button, down) }
            if case .select(let step) = event { self.moveSelection(step) }
            if case .tempo = event { self.updateMasterTempo() }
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
            startOrPause()
        case .cue:
            if down {
                if c.playing {
                    c.playing = false; c.motor = 0; c.position = cuePoint
                } else if abs(c.position - cuePoint) < c.fileRate * 0.05 {
                    c.releaseHolds()
                    previewing = true; c.playing = true; c.motor = 1
                } else {
                    cuePoint = c.snap(c.position)
                }
            } else if previewing {
                previewing = false; c.playing = false; c.motor = 0; c.position = cuePoint
            }
        case .searchFwd: c.search = down ? 4 : 0
        case .searchBack: c.search = down ? -4 : 0
        case .trackPrev where down:
            c.position = 0
        case .trackNext where down: loadNext()
        case .loopIn where down: c.loopIn = c.snap(c.position); c.loopBeats = 0
        case .loopOut where down:
            if c.loopIn >= 0 && c.position > c.loopIn {
                c.loopOut = c.snap(c.position); c.loopOn = true; c.loopBeats = 0
            }
        case .reloop where down:
            if c.loopOn { c.loopOn = false }
            else if c.loopIn >= 0 && c.loopOut > c.loopIn { c.loopOn = true; c.position = c.loopIn }
        case .direction where down: c.reverse.toggle()
        case .jogMode where down:
            settings.jogMode = c.jogMode == .vinyl ? JogMode.cdj.rawValue : JogMode.vinyl.rawValue
        case .masterTempo where down: settings.masterTempo.toggle()
        case .tempoRange where down:
            setRange([6: 10, 10: 16, 16: 100, 100: 6][c.tempoRange] ?? 10)
        case .loop16 where down: setBeatLoop(16)
        case .loop8 where down: setBeatLoop(8)
        case .loop4 where down: setBeatLoop(4)
        case .loop2 where down: setBeatLoop(2)
        case .beatSelect where down: cycleFXBeats()
        case .memory where down: storeHotCue()
        case .callFwd where down: jumpToHotCue(forward: true)
        case .callBack where down: jumpToHotCue(forward: false)
        case .delete where down: clearNearestHotCue()
        case .timeMode where down: showRemain.toggle()
        case .tagRemove where down: setSlip(!c.slip)
        case .info: setFXOn(down)                       // hold for the effect
        case .tagList where down: cycleFXKind()
        case .browse where down: screen = .library
        case .menu where down: screen = .setup
        case .back where down: screen = .player
        case .selectPush where down: loadSelected()
        case .eject where down: unload()
        default: break
        }
        refresh()
    }

    // MARK: Transport commands

    /// PLAY: если играет — пауза, если нет — играть. Перед запуском снимаем всё,
    /// что держит скорость на нуле (рука на блине, поиск, торможение, превью
    /// по CUE), и с конца трека возвращаемся на метку, иначе дека выглядит
    /// мёртвой: кнопку жмёшь, а ничего не происходит.
    func startOrPause() {
        let c = core
        if c.playing && !previewing {
            c.playing = false
        } else {
            previewing = false
            if fxOn && fxKind == .brake { setFXOn(false) }   // иначе экран врёт
            c.releaseHolds()
            if c.frames > 2 && c.position >= Double(c.frames - 2) {
                c.position = min(max(0, cuePoint), Double(c.frames - 2))
            }
            c.playing = true
        }
        refresh()
    }

    func setRange(_ range: Int) {
        settings.tempoRange = range
        core.tempoRange = range
        core.updateTempo()
        updateMasterTempo()
        refresh()
    }

    func jump(seconds: Double) {
        guard core.frames > 0 else { return }
        core.position = min(max(0, core.position + seconds * core.fileRate), Double(core.frames - 1))
    }

    func jumpBeats(_ beats: Double) {
        core.jumpBeats(beats)
        refresh()
    }

    /// Moves the on-screen tempo slider; the physical one wins when touched.
    func setTempoRaw(_ fraction: Double) {
        core.tempoValue = Int((min(max(fraction, 0), 1) * 127).rounded())
        core.updateTempo()
        updateMasterTempo()
        refresh()
    }

    func seek(fraction: Double) {
        guard core.frames > 0 else { return }
        core.position = min(max(0, fraction), 1) * Double(core.frames - 1)
    }

    func setBeatLoop(_ beats: Double) {
        core.setBeatLoop(beats)
        refresh()
    }

    func scaleLoop(_ factor: Double) {
        core.scaleLoop(factor)
        refresh()
    }

    func exitLoop() {
        core.loopOn = false
        refresh()
    }

    func setSlip(_ on: Bool) {
        core.slip = on
        slip = on
    }

    func setQuantize(_ on: Bool) {
        settings.quantize = on
    }

    func setJogMode(_ mode: JogMode) {
        settings.jogMode = mode.rawValue
    }

    /// Tap tempo: four taps are enough for the effects to lock on.
    func tapTempo() {
        let now = CACurrentMediaTime()
        tapTimes.append(now)
        tapTimes = tapTimes.filter { now - $0 < 3 }
        guard tapTimes.count >= 2 else { return }
        var gaps: [Double] = []
        for i in 1..<tapTimes.count { gaps.append(tapTimes[i] - tapTimes[i - 1]) }
        let average = gaps.reduce(0, +) / Double(gaps.count)
        guard average > 0.25, average < 1.6 else { return }
        let value = (60 / average * 100).rounded() / 100
        settings.fallbackBPM = value
        if core.bpm == 0 {
            core.firstBeat = core.position
            bpm = value
        }
    }

    // MARK: Hot cues

    func hotCue(_ index: Int) {
        guard core.frames > 0 else { return }
        if let frame = hotCues[index] {
            core.position = frame
            if !core.playing && settings.cueOnLoad { cuePoint = frame }
        } else {
            hotCues[index] = core.snap(core.position)
        }
    }

    func clearHotCue(_ index: Int) { hotCues[index] = nil }

    private func storeHotCue() {
        guard core.frames > 0, let free = hotCues.firstIndex(where: { $0 == nil }) else { return }
        hotCues[free] = core.snap(core.position)
    }

    private func clearNearestHotCue() {
        let position = core.position
        var best: (index: Int, distance: Double)?
        for (i, frame) in hotCues.enumerated() {
            guard let frame else { continue }
            let d = abs(frame - position)
            if best == nil || d < best!.distance { best = (i, d) }
        }
        if let best { hotCues[best.index] = nil }
    }

    private func jumpToHotCue(forward: Bool) {
        let position = core.position
        let set = hotCues.compactMap { $0 }.sorted()
        guard !set.isEmpty else { return }
        if forward {
            core.position = set.first(where: { $0 > position + 100 }) ?? set[0]
        } else {
            core.position = set.last(where: { $0 < position - 100 }) ?? set[set.count - 1]
        }
    }

    // MARK: Effects

    func setFXOn(_ on: Bool) {
        fxOn = on
        core.fx.on = on
        core.brakeHold = on && fxKind == .brake
        core.brakeSeconds = max(0.1, fxBeats * core.playedBeatSeconds)
    }

    func setFXKind(_ kind: FXKind) {
        fxKind = kind
        core.fx.kind = kind
        fxBeats = kind.defaultBeats
        core.fx.beats = fxBeats
        core.brakeHold = fxOn && kind == .brake
    }

    func setFXDepth(_ depth: Double) {
        fxDepth = depth
        core.fx.depth = depth
    }

    func setFXMix(_ mix: Double) {
        fxMix = mix
        core.fx.mix = mix
    }

    func setFXBand(_ band: FXBand) {
        fxBand = band
        core.fx.band = band
    }

    func setFXBeats(_ beats: Double) {
        fxBeats = beats
        core.fx.beats = beats
        core.brakeSeconds = max(0.1, beats * core.playedBeatSeconds)
    }

    private func cycleFXKind() {
        let all = FXKind.allCases
        let next = all[(all.firstIndex(of: fxKind).map { $0 + 1 } ?? 0) % all.count]
        setFXKind(next)
    }

    private func cycleFXBeats() {
        let steps: [Double] = [0.125, 0.25, 0.5, 1, 2, 4, 8]
        let next = steps.first(where: { $0 > fxBeats + 0.001 }) ?? steps[0]
        setFXBeats(next)
    }

    func setFilter(_ value: Double) {
        filter = value
        core.fx.colorFilter = value
    }

    func setColorKind(_ kind: ColorFX) {
        colorKind = kind
        core.fx.colorKind = kind
        core.fx.reset()
    }

    /// Палец отпустили: фильтр возвращается в центр, если не стоит замок.
    func releaseFilter() {
        if !filterLatched { setFilter(0) }
    }

    /// Палец отпустили: эффект гаснет, если не стоит замок.
    func releaseFX() {
        if !fxLatched { setFXOn(false) }
    }

    /// Замок на эффекте: включает его и оставляет включённым.
    func toggleFXLatch() {
        fxLatched.toggle()
        setFXOn(fxLatched)
    }

    func toggleFilterLatch() {
        filterLatched.toggle()
        if !filterLatched { setFilter(0) }
    }

    func cycleColorKind(_ delta: Int) {
        let all = ColorFX.allCases
        let i = all.firstIndex(of: colorKind) ?? 0
        setColorKind(all[(i + delta + all.count) % all.count])
    }

    func setBand(low: Double? = nil, mid: Double? = nil, high: Double? = nil, trim: Double? = nil) {
        if let low { lowGain = low; core.fx.low = low }
        if let mid { midGain = mid; core.fx.mid = mid }
        if let high { highGain = high; core.fx.high = high }
        if let trim { self.trim = trim; core.fx.trim = trim }
    }

    func resetMixer() {
        setBand(low: 1, mid: 1, high: 1, trim: 1)
        setFilter(0)
    }

    // MARK: Library

    func setQueue(_ tracks: [LibraryTrack]) {
        queue = tracks
        if queueIndex >= tracks.count { queueIndex = max(0, tracks.count - 1) }
    }

    func moveSelection(_ step: Int) {
        guard !queue.isEmpty else { return }
        queueIndex = min(max(0, queueIndex + step), queue.count - 1)
        if screen != .library { screen = .library }
    }

    func loadSelected() {
        guard queue.indices.contains(queueIndex) else { return }
        load(track: queue[queueIndex])
    }

    private func loadNext() {
        guard !queue.isEmpty else { return }
        queueIndex = min(queueIndex + 1, queue.count - 1)
        loadSelected()
    }

    func load(track: LibraryTrack) {
        guard let url = track.url else {
            error = "«\(track.title)»: это Apple Music по подписке, звук закрыт DRM"
            return
        }
        if let index = queue.firstIndex(of: track) { queueIndex = index }
        load(url: url, title: track.title, artist: track.artist, scoped: track.scoped)
        // Медиатека отдаёт обложку, не читая файл. Распаковка не на главном потоке.
        if let art = track.artwork {
            let key = track.id
            let serial = loadSerial
            Task { @MainActor [weak self] in
                let picture = await Artwork.fromLibrary(art, key: key, side: 300)
                guard let self, self.loadSerial == serial else { return }
                if picture != nil { self.cover = picture }
            }
        }
    }

    func load(url: URL, title: String? = nil, artist: String? = nil, scoped: Bool = true) {
        loading = true
        loadingTitle = title ?? url.deletingPathExtension().lastPathComponent
        loadingNote = settings.autoAnalyse ? "ЧИТАЮ ФАЙЛ И ИЩУ ТЕМП" : "ЧИТАЮ ФАЙЛ"
        // Нажатие в библиотеке должно куда-то вести, иначе непонятно, что трек
        // вообще взяли: уходим на плеер сразу, не дожидаясь чтения.
        screen = .player
        error = nil
        cover = nil
        loadSerial += 1
        let analyse = settings.autoAnalyse
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let opened = scoped ? url.startAccessingSecurityScopedResource() : false
            defer { if opened { url.stopAccessingSecurityScopedResource() } }
            do {
                let track = try TrackLoader.load(url: url, title: title, artist: artist, analyse: analyse)
                DispatchQueue.main.async { self?.install(track) }
            } catch {
                DispatchQueue.main.async {
                    self?.loading = false
                    self?.error = error.localizedDescription
                }
            }
        }
    }

    func unload() {
        let c = core
        c.playing = false
        c.motor = 0
        c.frames = 0
        let old = current
        current = nil
        c.left = nil; c.right = nil
        cover = nil
        trackTitle = "Нет трека"
        trackArtist = ""
        trackFormat = "МУЗЫКА слева: выбрать трек"
        peaks = []; lowPeaks = []; midPeaks = []; highPeaks = []
        overview = []; overviewLow = []; overviewHigh = []
        waveToken += 1
        totalFrames = 0
        bpm = 0
        hotCues = Array(repeating: nil, count: 8)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { old?.release() }
    }

    func analyseAgain() {
        guard let track = current, !loading else { return }
        loading = true
        loadingTitle = trackTitle
        loadingNote = "ИЩУ ТЕМП"
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = BeatAnalyzer.analyze(mono: track.left, frames: track.frames, rate: track.rate)
            DispatchQueue.main.async {
                guard let self else { return }
                self.loading = false
                guard let result else { self.error = "Не удалось найти темп"; return }
                self.core.bpm = result.bpm
                self.core.firstBeat = result.firstBeat
                self.bpm = result.bpm
                self.bpmConfidence = result.confidence
            }
        }
    }

    /// Nudges the whole grid, for when the beats land a hair off.
    func nudgeGrid(seconds: Double) {
        guard core.bpm > 0 else { return }
        core.firstBeat = max(0, core.firstBeat + seconds * core.fileRate)
    }

    func setBPM(_ value: Double) {
        guard value > 40, value < 220 else { return }
        core.bpm = value
        bpm = value
    }

    private func install(_ track: TrackData) {
        let c = core
        let old = current
        c.playing = false; c.motor = 0
        c.frames = 0                                   // audio thread goes quiet first
        c.left = track.left; c.right = track.right; c.fileRate = track.rate
        c.position = 0; c.loopIn = -1; c.loopOut = -1; c.loopOn = false; c.loopBeats = 0
        c.bpm = track.bpm; c.firstBeat = track.firstBeat
        c.frames = track.frames
        c.fx.reset()
        current = track
        cuePoint = 0; previewing = false
        hotCues = Array(repeating: nil, count: 8)
        if let data = track.artwork, let picture = UIImage(data: data) { cover = picture }
        trackTitle = track.title
        trackArtist = track.artist
        fileRate = track.rate
        totalFrames = Double(track.frames)
        bpm = track.bpm
        bpmConfidence = track.confidence
        trackFormat = "\(track.format) · \(clock(track.duration, tenths: false))"
        peaks = track.peaks
        lowPeaks = track.lowPeaks
        midPeaks = track.midPeaks
        highPeaks = track.highPeaks
        overview = track.overview
        overviewLow = track.overviewLow
        overviewHigh = track.overviewHigh
        waveToken += 1
        loading = false
        error = nil
        if settings.slipOnLoad { setSlip(true) }
        // Free the old track once the audio thread can no longer be in it.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { old?.release() }
    }

    // MARK: Screen

    /// Publishes only what changed, so the screen redraws as little as it can.
    private func refresh() {
        let c = core
        // Сторож: дека играет, а движок встал — поднимаем сами, не дожидаясь
        // уведомления. Иначе тишина до передёргивания разъёма.
        if c.playing && !engine.isRunning && Date().timeIntervalSince(reviveAt) > 1.5 {
            restartAudio("движок остановился")
        }
        update(\.tempoPercent, (c.tempo - 1) * 100)
        update(\.tempoRaw, Double(c.tempoValue) / 127)
        update(\.tempoRange, c.tempoRange)
        update(\.playing, c.playing)
        update(\.jogVinyl, c.jogMode == .vinyl)
        update(\.reverse, c.reverse)
        update(\.touched, c.touched)
        update(\.slip, c.slip)
        update(\.quantize, c.quantize)
        update(\.loopOn, c.loopOn)
        update(\.loopIn, c.loopIn)
        update(\.loopOut, c.loopOut)
        update(\.loopBeats, c.loopBeats)
        update(\.level, c.peak)
        update(\.fxMeter, c.fx.meter)
        update(\.vinylRamp, c.rampSeconds)
        update(\.beatFrames, c.bpm > 0 ? c.beatFrames : 0)
        update(\.firstBeat, c.firstBeat)
        guard c.frames > 0 else { return }
        update(\.positionFrames, c.position)
        let elapsed = c.position / c.fileRate
        update(\.elapsedText, clock(elapsed))
        update(\.remainText, "-" + clock(Double(c.frames) / c.fileRate - elapsed))
        if c.bpm > 0 {
            update(\.playedBPMText, String(format: "%.2f", c.bpm * c.tempo))
            let beats = (c.position - c.firstBeat) / c.beatFrames
            if beats >= 0 {
                let index = Int(beats)
                let perSquare = 4 * max(1, settings.squareBars)
                update(\.beatText, "\(index / perSquare + 1).\(index % perSquare / 4 + 1).\(index % 4 + 1)")
            } else {
                update(\.beatText, "--")
            }
        } else {
            update(\.playedBPMText, "---")
            update(\.beatText, "--")
        }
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
