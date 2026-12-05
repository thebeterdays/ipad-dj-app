import Foundation
import QuartzCore

/// What a touch of the platter top means.
enum JogMode: Int, CaseIterable {
    case vinyl = 0      // touching stops the track and scratches, like vinyl
    case cdj = 1        // touching does nothing, turning only bends the pitch

    var name: String { self == .vinyl ? "VINYL" : "CDJ" }
}

/// Playback state shared by the audio thread, the MIDI thread and the screen.
/// Plain variables on purpose: the audio thread never waits for a lock, and a
/// parameter that lands one buffer late cannot be heard.
final class DeckCore {
    // MARK: Track

    var left: UnsafeMutablePointer<Float>?
    var right: UnsafeMutablePointer<Float>?
    var frames = 0
    var fileRate = 44_100.0

    // MARK: Beat grid

    /// 0 while the track has not been analysed.
    var bpm = 0.0
    /// Frame of the first beat of the grid.
    var firstBeat = 0.0
    /// Used by the effects when there is no grid yet.
    var fallbackBPM = 120.0

    var beatFrames: Double {
        let value = bpm > 0 ? bpm : fallbackBPM
        return fileRate * 60 / max(40, value)
    }

    /// Beats per second as actually heard, tempo slider included.
    var playedBeatSeconds: Double {
        let value = bpm > 0 ? bpm : fallbackBPM
        return 60 / max(40, value) / max(0.1, abs(tempo))
    }

    // MARK: Transport

    var position = 0.0          // in track frames
    var playing = false
    var motor = 0.0             // 0...1, a platter needs a moment to spin up
    var rampSeconds = 0.0       // VINYL SPEED ADJUST: spin-up and brake time
    var reverse = false
    var search = 0.0            // ±4 while SEARCH is held

    /// BRAKE effect: the platter slows to a stop and comes back.
    var brakeHold = false
    var brakeSeconds = 2.0
    private var brakeFactor = 1.0

    // MARK: Slip

    /// SLIP: the track keeps running underneath, whatever you do on top.
    var slip = false
    private(set) var slipPosition = 0.0
    private var slipping = false

    // MARK: Tempo

    var tempoValue = 64         // raw 0...127 from the slider
    var tempoRange = 10         // percent: 6, 10, 16 or 100 (wide)
    var tempo = 1.0

    // MARK: Jog

    var jogMode: JogMode = .vinyl
    /// Some units report the touch sensor the other way round; the setting
    /// screen shows what arrives so this can be matched to the hardware.
    var touchInverted = false
    var touched = false
    var scratch = 0.0           // platter speed while touched, 1 = normal
    var bend = 0.0              // temporary nudge from turning by the edge
    var jogNormal = 6.0         // jog value that equals normal speed
    var bendStrength = 0.1
    var lastJogTime = 0.0
    var releaseTime = 0.0
    var vinylKnob = -10

    // MARK: Loop

    var loopIn = -1.0
    var loopOut = -1.0
    var loopOn = false
    /// Length of the last beat loop, 0 when the loop was set by hand.
    var loopBeats = 0.0
    var quantize = true

    // MARK: Sound chain

    let fx = FXEngine()

    /// Output level for the screen's meter, 0...1.
    private(set) var peak = 0.0

    private var smooth = 0.0
    private var outRate = 44_100.0

    func updateTempo() {
        tempo = 1 + Double(tempoValue - 64) / 64 * Double(tempoRange) / 100
    }

    // MARK: Beat helpers

    /// Nearest beat to a frame; the frame itself when there is no grid.
    func snap(_ frame: Double) -> Double {
        guard bpm > 0, quantize else { return frame }
        let beat = beatFrames
        guard beat > 1 else { return frame }
        let n = ((frame - firstBeat) / beat).rounded()
        return max(0, firstBeat + n * beat)
    }

    func setBeatLoop(_ beats: Double) {
        guard frames > 1 else { return }
        let beat = beatFrames
        guard beat > 1 else { return }
        let start = snap(position)
        loopIn = start
        loopOut = min(start + beats * beat, Double(frames - 1))
        loopBeats = beats
        loopOn = true
    }

    /// Doubles or halves the loop, keeping its start.
    func scaleLoop(_ factor: Double) {
        guard loopOn, loopOut > loopIn else { return }
        let length = (loopOut - loopIn) * factor
        guard length > fileRate * 0.01 else { return }
        loopOut = min(loopIn + length, Double(frames - 1))
        if loopBeats > 0 { loopBeats *= factor }
    }

    func jumpBeats(_ beats: Double) {
        guard frames > 1 else { return }
        let target = position + beats * beatFrames
        position = min(max(0, snap(target)), Double(frames - 1))
    }

    // MARK: MIDI thread

    func jog(_ value: Int, edge: Bool) {
        let now = CACurrentMediaTime()
        lastJogTime = now
        if touched && !edge {
            scratch = Double(value) / jogNormal
        } else if edge || now - releaseTime > 0.5 {
            // The platter keeps spinning for a moment after the hand lets go:
            // those messages are ignored so the track does not jump ahead.
            bend = Double(value) / jogNormal * bendStrength
        }
    }

    /// Снимает всё, что может держать деку на нуле: рука на блине, поиск,
    /// торможение, подталкивание. Нужна кнопке PLAY, чтобы она всегда работала,
    /// даже если какое-то сообщение от CDJ потерялось или пришло наоборот.
    func releaseHolds() {
        touched = false
        scratch = 0
        bend = 0
        search = 0
        brakeHold = false
    }

    func touch(_ down: Bool) {
        let real = touchInverted ? !down : down
        touched = real && jogMode == .vinyl
        scratch = 0
        if !real { releaseTime = CACurrentMediaTime() }
    }

    func vinylSpeed(_ value: Int) {
        // The knob jitters by a step or two even when nobody touches it.
        guard abs(value - vinylKnob) > 2 || value == 0 || value == 127 else { return }
        vinylKnob = value
        // Верхняя граница 2 с: при 3 с старт выглядит как «кнопка не работает».
        rampSeconds = Double(value) / 127 * 2
    }

    // MARK: Audio thread

    func render(frameCount: Int, outRate: Double, l: UnsafeMutablePointer<Float>, r: UnsafeMutablePointer<Float>) {
        if outRate != self.outRate { self.outRate = outRate }
        let n = frames
        guard let L = left, let R = right, n > 4 else {
            for i in 0..<frameCount { l[i] = 0; r[i] = 0 }
            peak = 0
            fx.beatSeconds = playedBeatSeconds
            fx.process(l, r, count: frameCount)
            return
        }

        // The jog only reports while it moves: no news means it stopped.
        if CACurrentMediaTime() - lastJogTime > 0.06 { scratch = 0; bend = 0 }

        let step = fileRate / outRate
        let motorStep = rampSeconds > 0.02 ? 1 / (rampSeconds * outRate) : 1
        let brakeStep = 1 / (max(0.05, brakeSeconds) * outRate)
        let last = Double(n - 1)
        let loopActive = loopOn && loopOut > loopIn + 4
        var level: Float = 0

        for i in 0..<frameCount {
            // Motor.
            let target = playing ? 1.0 : 0.0
            if motor < target { motor = min(target, motor + motorStep) }
            else if motor > target { motor = max(target, motor - motorStep) }

            // BRAKE effect rides on top of the motor.
            if brakeHold { brakeFactor = max(0, brakeFactor - brakeStep) }
            else if brakeFactor < 1 { brakeFactor = min(1, brakeFactor + brakeStep) }

            // Speed of the platter this sample.
            let normal = motor * tempo
            var speed: Double
            if touched { speed = scratch }
            else if search != 0 { speed = search }
            else { speed = normal * (reverse ? -1 : 1) + bend }
            speed *= brakeFactor
            smooth += (speed - smooth) * 0.004          // ~5 ms, kills clicks

            // Read the track, four-point Hermite so scratching stays clean.
            let idx = Int(position)
            if idx >= 1 && idx < n - 2 {
                let f = Float(position - Double(idx))
                l[i] = hermite(L[idx - 1], L[idx], L[idx + 1], L[idx + 2], f)
                r[i] = hermite(R[idx - 1], R[idx], R[idx + 1], R[idx + 2], f)
            } else if idx >= 0 && idx < n - 1 {
                let f = Float(position - Double(idx))
                l[i] = L[idx] + (L[idx + 1] - L[idx]) * f
                r[i] = R[idx] + (R[idx + 1] - R[idx]) * f
            } else {
                l[i] = 0; r[i] = 0
            }
            level = max(level, abs(l[i]))

            // Move the playhead.
            position += smooth * step

            // The shadow playhead of SLIP keeps the original timeline.
            let interrupted = touched || loopActive || reverse || search != 0
            if slip && interrupted {
                if !slipping { slipping = true; slipPosition = position }
                slipPosition += normal * step
                if slipPosition > last { slipPosition = last }
            } else if slipping {
                slipping = false
                position = slipPosition
            } else {
                slipPosition = position
            }

            // Loop.
            if loopActive {
                if smooth > 0 && position >= loopOut { position -= loopOut - loopIn }
                else if smooth < 0 && position < loopIn { position += loopOut - loopIn }
            }

            if position < 0 { position = 0 }
            else if position > last {
                position = last
                playing = false
                motor = 0
                smooth = 0
            }
        }

        // Effects run on the whole block.
        fx.beatSeconds = playedBeatSeconds
        fx.process(l, r, count: frameCount)

        var out: Float = 0
        for i in 0..<frameCount { out = max(out, abs(l[i])) }
        peak = Double(max(level, out))
    }

    @inline(__always)
    private func hermite(_ y0: Float, _ y1: Float, _ y2: Float, _ y3: Float, _ f: Float) -> Float {
        let c0 = y1
        let c1 = 0.5 * (y2 - y0)
        let c2 = y0 - 2.5 * y1 + 2 * y2 - 0.5 * y3
        let c3 = 0.5 * (y3 - y0) + 1.5 * (y1 - y2)
        return ((c3 * f + c2) * f + c1) * f + c0
    }
}
