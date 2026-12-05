import Accelerate
import Foundation

/// Finds the tempo and where the beats sit. Runs off the audio thread.
///
/// The method is the usual one: build an onset envelope, autocorrelate it,
/// score every candidate tempo with a comb of its multiples, then look for
/// the phase that lines the beats up with the loudest onsets.
enum BeatAnalyzer {

    struct Result {
        let bpm: Double
        /// Frame of the first beat of the grid.
        let firstBeat: Double
        /// 0...1, how clearly the tempo stood out.
        let confidence: Double
    }

    static let hop = 512

    static func analyze(mono: UnsafePointer<Float>, frames: Int, rate: Double) -> Result? {
        guard frames > Int(rate * 4) else { return nil }

        // 1. Onset envelope: energy of each hop, then its rise.
        let hops = frames / hop
        guard hops > 64 else { return nil }
        var energy = [Float](repeating: 0, count: hops)
        for h in 0..<hops {
            var sum: Float = 0
            vDSP_svesq(mono + h * hop, 1, &sum, vDSP_Length(hop))
            energy[h] = sqrt(sum / Float(hop))
        }

        var flux = [Float](repeating: 0, count: hops)
        for h in 1..<hops {
            flux[h] = max(0, energy[h] - energy[h - 1])
        }
        // Take the local background out, so a loud chorus does not outvote
        // a quiet intro.
        let window = 24
        var cleaned = [Float](repeating: 0, count: hops)
        flux.withUnsafeBufferPointer { raw in
            guard let base = raw.baseAddress else { return }
            for h in 0..<hops {
                let a = max(0, h - window), b = min(hops, h + window)
                var mean: Float = 0
                vDSP_meanv(base + a, 1, &mean, vDSP_Length(b - a))
                cleaned[h] = max(0, base[h] - mean)
            }
        }
        flux = cleaned
        var top: Float = 0
        vDSP_maxv(flux, 1, &top, vDSP_Length(hops))
        guard top > 0 else { return nil }
        vDSP_vsdiv(flux, 1, &top, &flux, 1, vDSP_Length(hops))

        // 2. Autocorrelation of the envelope, up to three seconds of lag.
        let hopRate = rate / Double(hop)
        let maxLag = min(hops - 2, Int(hopRate * 3))
        guard maxLag > 8 else { return nil }
        var ac = [Double](repeating: 0, count: maxLag + 1)
        flux.withUnsafeBufferPointer { raw in
            guard let base = raw.baseAddress else { return }
            for lag in 1...maxLag {
                var sum: Float = 0
                vDSP_dotpr(base, 1, base + lag, 1, &sum, vDSP_Length(hops - lag))
                ac[lag] = Double(sum) / Double(hops - lag)
            }
        }

        // 3. Score each tempo by the comb of its first four beats.
        var best = (score: -1.0, bpm: 0.0)
        var bpm = 60.0
        while bpm <= 200.0 {
            let lag = 60 * hopRate / bpm
            if lag * 4 <= Double(maxLag) {
                var score = 0.0
                for k in 1...4 {
                    score += value(ac, lag * Double(k)) / Double(k)
                }
                // Tempos away from the middle of the dance floor need to be
                // clearly better to win.
                let centre = exp(-pow((log(bpm) - log(128.0)) / 0.45, 2) * 0.5)
                score *= 0.55 + 0.45 * centre
                if score > best.score { best = (score, bpm) }
            }
            bpm += 0.02
        }
        guard best.bpm > 0 else { return nil }

        // 4. Octave check: a tempo that fits the dance range is more likely.
        var chosen = best.bpm
        while chosen < 82 { chosen *= 2 }
        while chosen > 178 { chosen /= 2 }

        // 5. Phase: slide a pulse train and keep the offset that collects
        // the most onset energy.
        let beatHops = 60 * hopRate / chosen
        let steps = max(2, Int(beatHops.rounded()))
        var bestPhase = (score: -1.0, offset: 0.0)
        for s in 0..<steps {
            let offset = Double(s)
            var score = 0.0
            var p = offset
            while p < Double(hops - 1) {
                let i = Int(p)
                let f = Float(p - Double(i))
                score += Double(flux[i] + (flux[i + 1] - flux[i]) * f)
                p += beatHops
            }
            if score > bestPhase.score { bestPhase = (score, offset) }
        }

        let firstBeat = bestPhase.offset * Double(hop)
        let confidence = min(1, best.score / 0.35)
        return Result(bpm: (chosen * 100).rounded() / 100,
                      firstBeat: max(0, firstBeat),
                      confidence: confidence)
    }

    /// Autocorrelation read at a fractional lag.
    private static func value(_ ac: [Double], _ lag: Double) -> Double {
        let i = Int(lag)
        guard i >= 1, i + 1 < ac.count else { return 0 }
        let f = lag - Double(i)
        return ac[i] + (ac[i + 1] - ac[i]) * f
    }
}
