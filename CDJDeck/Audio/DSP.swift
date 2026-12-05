import Foundation

// Building blocks for the deck's sound. Everything here runs on the audio
// thread, so: no allocation, no locks, no ARC traffic inside the loops.
// Buffers are taken once in init and given back in deinit.

// MARK: - Filters

/// State-variable filter (topology-preserving transform, Andy Simper).
/// Stays stable while the cutoff is swept, which the colour filter does
/// on every touch of the knob.
struct SVF {
    private var ic1eq = 0.0, ic2eq = 0.0
    private var k = 0.0, a1 = 1.0, a2 = 0.0, a3 = 0.0

    mutating func set(cutoff: Double, q: Double, rate: Double) {
        let f = min(max(cutoff, 15), rate * 0.45)
        let g = tan(Double.pi * f / rate)
        k = 1 / max(0.25, q)
        a1 = 1 / (1 + g * (g + k))
        a2 = g * a1
        a3 = g * a2
    }

    /// Low, band and high output for one sample.
    @inline(__always)
    mutating func process(_ x: Double) -> (low: Double, band: Double, high: Double) {
        let v3 = x - ic2eq
        let v1 = a1 * ic1eq + a2 * v3
        let v2 = ic2eq + a2 * ic1eq + a3 * v3
        ic1eq = 2 * v1 - ic1eq
        ic2eq = 2 * v2 - ic2eq
        return (v2, v1, x - k * v1 - v2)
    }

    mutating func reset() { ic1eq = 0; ic2eq = 0 }
}

/// One second-order section. Two in series give the 24 dB/oct slopes that
/// make an isolator sound like an isolator and not like a tone control.
struct Biquad {
    private var b0 = 1.0, b1 = 0.0, b2 = 0.0, a1 = 0.0, a2 = 0.0
    private var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0

    mutating func lowpass(_ f: Double, _ rate: Double, q: Double = 0.7071) {
        let (cs, alpha) = Self.shape(f, rate, q)
        let a0 = 1 + alpha
        b0 = (1 - cs) / 2 / a0
        b1 = (1 - cs) / a0
        b2 = b0
        a1 = -2 * cs / a0
        a2 = (1 - alpha) / a0
    }

    mutating func highpass(_ f: Double, _ rate: Double, q: Double = 0.7071) {
        let (cs, alpha) = Self.shape(f, rate, q)
        let a0 = 1 + alpha
        b0 = (1 + cs) / 2 / a0
        b1 = -(1 + cs) / a0
        b2 = b0
        a1 = -2 * cs / a0
        a2 = (1 - alpha) / a0
    }

    private static func shape(_ f: Double, _ rate: Double, _ q: Double) -> (Double, Double) {
        let w = 2 * Double.pi * min(max(f, 15), rate * 0.45) / rate
        return (cos(w), sin(w) / (2 * max(0.2, q)))
    }

    @inline(__always)
    mutating func process(_ x: Double) -> Double {
        let y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2 = x1; x1 = x
        y2 = y1; y1 = y
        return y
    }

    mutating func reset() { x1 = 0; x2 = 0; y1 = 0; y2 = 0 }
}

/// Three-band isolator in the spirit of a DJM: each band can be killed.
/// Crossovers at 300 Hz and 3 kHz, 24 dB/oct.
struct Isolator {
    private var lowA = Biquad(), lowB = Biquad()
    private var midHiA = Biquad(), midHiB = Biquad()
    private var midLoA = Biquad(), midLoB = Biquad()
    private var hiA = Biquad(), hiB = Biquad()

    mutating func prepare(rate: Double) {
        lowA.lowpass(300, rate); lowB.lowpass(300, rate)
        midHiA.highpass(300, rate); midHiB.highpass(300, rate)
        midLoA.lowpass(3000, rate); midLoB.lowpass(3000, rate)
        hiA.highpass(3000, rate); hiB.highpass(3000, rate)
    }

    /// Три полосы по отдельности: нужно, когда эффект работает только по одной.
    @inline(__always)
    mutating func split(_ x: Double) -> (low: Double, mid: Double, high: Double) {
        let l = lowB.process(lowA.process(x))
        let m = midLoB.process(midLoA.process(midHiB.process(midHiA.process(x))))
        let h = hiB.process(hiA.process(x))
        return (l, m, h)
    }

    @inline(__always)
    mutating func process(_ x: Double, low: Double, mid: Double, high: Double) -> Double {
        let (l, m, h) = split(x)
        return l * low + m * mid + h * high
    }

    mutating func reset() {
        lowA.reset(); lowB.reset(); midHiA.reset(); midHiB.reset()
        midLoA.reset(); midLoB.reset(); hiA.reset(); hiB.reset()
    }
}

/// One-pole allpass, the brick a phaser is built from.
struct Allpass1 {
    private var z = 0.0

    @inline(__always)
    mutating func process(_ x: Double, _ c: Double) -> Double {
        let y = -c * x + z
        z = x + c * y
        return y
    }

    mutating func reset() { z = 0 }
}

// MARK: - Delay

/// Ring buffer with fractional reads: the base of echo, flanger and spiral.
final class DelayLine {
    private let buf: UnsafeMutablePointer<Float>
    let size: Int
    private var w = 0

    init(maxFrames: Int) {
        size = max(64, maxFrames)
        buf = .allocate(capacity: size)
        buf.initialize(repeating: 0, count: size)
    }

    deinit { buf.deallocate() }

    func clear() { buf.update(repeating: 0, count: size) }

    @inline(__always)
    func write(_ x: Float) {
        buf[w] = x
        w += 1
        if w >= size { w = 0 }
    }

    /// Reads `delay` frames back from the write head, linearly interpolated.
    @inline(__always)
    func read(_ delay: Double) -> Float {
        let d = min(max(delay, 1), Double(size - 2))
        var p = Double(w) - d
        if p < 0 { p += Double(size) }
        let i = Int(p)
        let f = Float(p - Double(i))
        let j = i + 1 >= size ? 0 : i + 1
        return buf[i] + (buf[j] - buf[i]) * f
    }
}

// MARK: - Reverb

/// Freeverb: eight comb filters into four allpasses per channel. All twelve
/// lines of both channels live in one buffer, so the audio thread never
/// touches anything but plain memory.
final class Reverb {
    private static let combTune = [1116, 1188, 1277, 1356, 1422, 1491, 1557, 1617]
    private static let allTune = [556, 441, 341, 225]
    private static let spread = 23
    private static let lines = 24          // (8 comb + 4 allpass) x 2 channels

    private let buf: UnsafeMutablePointer<Float>
    private var off = [Int](repeating: 0, count: lines)
    private var len = [Int](repeating: 1, count: lines)
    private var idx = [Int](repeating: 0, count: lines)
    private var damp = [Double](repeating: 0, count: 16)
    private let total: Int

    /// 0...1: how long the tail rings.
    var size = 0.8
    /// 0...1: how dark the tail is.
    var damping = 0.35

    init(rate: Double) {
        let scale = max(0.5, rate / 44_100)
        var offsets: [Int] = []
        var lengths: [Int] = []
        var sum = 0
        for channel in 0..<2 {
            let extra = channel == 1 ? Self.spread : 0
            for t in Self.combTune {
                let n = Int(Double(t + extra) * scale)
                offsets.append(sum); lengths.append(n); sum += n
            }
            for t in Self.allTune {
                let n = Int(Double(t + extra) * scale)
                offsets.append(sum); lengths.append(n); sum += n
            }
        }
        total = sum
        buf = .allocate(capacity: total)
        buf.initialize(repeating: 0, count: total)
        off = offsets
        len = lengths
    }

    deinit { buf.deallocate() }

    func clear() {
        buf.update(repeating: 0, count: total)
        for i in damp.indices { damp[i] = 0 }
    }

    /// Adds the reverb of `inL`/`inR` to the wet outputs.
    @inline(__always)
    func process(_ inL: Double, _ inR: Double) -> (Double, Double) {
        let feedback = 0.7 + 0.28 * min(max(size, 0), 1)
        let d = min(max(damping, 0), 1) * 0.4
        let input = (inL + inR) * 0.015
        var out = (0.0, 0.0)

        for channel in 0..<2 {
            var acc = 0.0
            let base = channel * 12
            for c in 0..<8 {
                let line = base + c
                let p = off[line] + idx[line]
                let y = Double(buf[p])
                let state = damp[channel * 8 + c] * d + y * (1 - d)
                damp[channel * 8 + c] = state
                buf[p] = Float(input + state * feedback)
                idx[line] += 1
                if idx[line] >= len[line] { idx[line] = 0 }
                acc += y
            }
            for a in 0..<4 {
                let line = base + 8 + a
                let p = off[line] + idx[line]
                let y = Double(buf[p])
                buf[p] = Float(acc + y * 0.5)
                idx[line] += 1
                if idx[line] >= len[line] { idx[line] = 0 }
                acc = y - acc
            }
            if channel == 0 { out.0 = acc } else { out.1 = acc }
        }
        return out
    }
}

// MARK: - Helpers

/// Keeps a value moving smoothly, so knobs never click.
struct Smoothed {
    private var value: Double
    private let coefficient: Double

    init(_ start: Double, ms: Double = 8, rate: Double = 44_100) {
        value = start
        coefficient = 1 - exp(-1 / (ms / 1000 * rate))
    }

    @inline(__always)
    mutating func next(_ target: Double) -> Double {
        value += (target - value) * coefficient
        return value
    }

    mutating func reset(_ to: Double) { value = to }
}

/// Soft knee limiter: loud effects stay inside the rails instead of
/// crunching the iPad's output.
@inline(__always)
func softClip(_ x: Double) -> Double {
    if x > 1.2 { return 1.0 }
    if x < -1.2 { return -1.0 }
    return x - (x * x * x) / 4.32
}
