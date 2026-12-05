import Foundation
import QuartzCore

/// Playback state shared by the audio thread, the MIDI thread and the screen.
/// Plain variables on purpose: no locks on the audio thread.
final class DeckCore {
    // Track, decoded into memory (left == right for mono files).
    var left: UnsafeMutablePointer<Float>?
    var right: UnsafeMutablePointer<Float>?
    var frames = 0
    var fileRate = 44_100.0

    // Transport.
    var position = 0.0        // in track frames
    var playing = false
    var motor = 0.0           // 0...1, ramps up/down like a turntable motor
    var rampSeconds = 0.0     // from VINYL SPEED ADJUST
    var reverse = false
    var search = 0.0          // +-4 while SEARCH is held

    // Tempo slider.
    var tempoValue = 64       // raw 0...127
    var tempoRange = 10       // percent: 6, 10 or 16
    var tempo = 1.0

    // Jog.
    var vinylMode = true      // JOG MODE: VINYL scratches when the top is touched
    var touched = false
    var scratch = 0.0         // platter speed while touched (1 = normal speed)
    var bend = 0.0            // temporary speed change from turning by the edge
    var jogNormal = 6.0       // jog value that equals normal speed (calibrate on screen)
    var lastJogTime = 0.0
    var releaseTime = 0.0
    var vinylKnob = -10

    // Loop.
    var loopIn = -1.0
    var loopOut = -1.0
    var loopOn = false

    private var smooth = 0.0

    func updateTempo() {
        tempo = 1 + Double(tempoValue - 64) / 64 * Double(tempoRange) / 100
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
            bend = Double(value) / jogNormal * 0.1
        }
    }

    func touch(_ down: Bool) {
        touched = down && vinylMode
        scratch = 0
        if !down { releaseTime = CACurrentMediaTime() }
    }

    func vinylSpeed(_ value: Int) {
        // The knob jitters by 1-2 steps even when nobody touches it.
        guard abs(value - vinylKnob) > 2 || value == 0 || value == 127 else { return }
        vinylKnob = value
        rampSeconds = Double(value) / 127 * 3
    }

    // MARK: Audio thread

    func render(frameCount: Int, outRate: Double, l: UnsafeMutablePointer<Float>, r: UnsafeMutablePointer<Float>) {
        let n = frames
        guard let L = left, let R = right, n > 1 else {
            for i in 0..<frameCount { l[i] = 0; r[i] = 0 }
            return
        }
        // The jog only reports while it moves: no news means it stopped.
        if CACurrentMediaTime() - lastJogTime > 0.06 { scratch = 0; bend = 0 }

        let step = fileRate / outRate
        let motorStep = rampSeconds > 0.02 ? 1 / (rampSeconds * outRate) : 1
        let last = Double(n - 1)
        for i in 0..<frameCount {
            let target = playing ? 1.0 : 0.0
            if motor < target { motor = min(target, motor + motorStep) }
            else if motor > target { motor = max(target, motor - motorStep) }

            let speed: Double
            if touched { speed = scratch }
            else if search != 0 { speed = search }
            else { speed = motor * tempo * (reverse ? -1 : 1) + bend }
            smooth += (speed - smooth) * 0.004          // ~5 ms, avoids clicks

            let idx = Int(position)
            if idx >= 0 && idx < n - 1 {
                let f = Float(position - Double(idx))
                l[i] = L[idx] + (L[idx + 1] - L[idx]) * f
                r[i] = R[idx] + (R[idx + 1] - R[idx]) * f
            } else {
                l[i] = 0; r[i] = 0
            }

            position += smooth * step
            if loopOn && loopOut > loopIn && smooth > 0 && position >= loopOut {
                position -= loopOut - loopIn
            }
            if position < 0 { position = 0 }
            else if position > last { position = last; playing = false; motor = 0 }
        }
    }
}
