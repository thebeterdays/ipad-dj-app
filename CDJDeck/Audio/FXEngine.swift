import Foundation

/// Beat effects, named after the ones on a DJM so the muscle memory carries
/// over. Every time is a multiple of a beat, taken from the track's BPM and
/// the tempo slider.
enum FXKind: Int, CaseIterable, Identifiable {
    case echo, delay, pingPong, reverb, spiral, flanger, phaser, trans, roll, helix, brake

    var id: Int { rawValue }

    var name: String {
        switch self {
        case .echo: return "ECHO"
        case .delay: return "DELAY"
        case .pingPong: return "PING PONG"
        case .reverb: return "REVERB"
        case .spiral: return "SPIRAL"
        case .flanger: return "FLANGER"
        case .phaser: return "PHASER"
        case .trans: return "TRANS"
        case .roll: return "ROLL"
        case .helix: return "HELIX"
        case .brake: return "BRAKE"
        }
    }

    var hint: String {
        switch self {
        case .echo: return "Повторы, затухающие в хвост"
        case .delay: return "Одно повторение в такт"
        case .pingPong: return "Повторы бегают между каналами"
        case .reverb: return "Зал: от комнаты до собора"
        case .spiral: return "Эхо, уходящее вверх по высоте"
        case .flanger: return "Металлический свист, качается в такт"
        case .phaser: return "Мягкое космическое качание"
        case .trans: return "Ритмичный обрыв звука"
        case .roll: return "Застывший кусок, крутится по кругу"
        case .helix: return "Слои поверх слоёв, растёт к дропу"
        case .brake: return "Торможение блина до остановки"
        }
    }

    /// Where the beat selector starts for this effect.
    var defaultBeats: Double {
        switch self {
        case .trans, .roll: return 0.5
        case .flanger, .phaser, .reverb, .brake: return 4
        default: return 1
        }
    }

    /// Effects that work on the platter instead of the sound.
    var isTransport: Bool { self == .brake }
}

/// The deck's sound chain after the platter: trim, three-band isolator,
/// colour filter and one beat effect. Parameters are plain variables written
/// from the screen or the MIDI thread and read on the audio thread; a value
/// that arrives a buffer late is inaudible, and nothing here ever blocks.
/// «Цветные» эффекты, как ручка SOUND COLOR на DJM: одна ручка от центра
/// в обе стороны, работает всегда, независимо от бит-эффекта.
enum ColorFX: Int, CaseIterable, Identifiable {
    case filter = 0, sweep, crush, dubEcho, noise, space
    var id: Int { rawValue }

    var name: String {
        switch self {
        case .filter: return "ФИЛЬТР"
        case .sweep: return "SWEEP"
        case .crush: return "CRUSH"
        case .dubEcho: return "DUB ECHO"
        case .noise: return "NOISE"
        case .space: return "SPACE"
        }
    }

    /// Что делают левая и правая половины хода.
    var hint: String {
        switch self {
        case .filter: return "влево — срез верха, вправо — срез низа"
        case .sweep: return "узкая полоса едет за пальцем"
        case .crush: return "влево — грубее частота, вправо — грубее биты"
        case .dubEcho: return "короткое эхо с тёмным хвостом"
        case .noise: return "подмешивает шум, влево низкий, вправо высокий"
        case .space: return "отправляет звук в зал"
        }
    }
}

/// Полоса, по которой работает эффект. Остальной спектр идёт мимо сухим,
/// как band-isolate у Beat FX на DJM.
enum FXBand: Int, CaseIterable, Identifiable {
    case all = 0, low, mid, high
    var id: Int { rawValue }
    var name: String {
        switch self {
        case .all: return "ВЕСЬ"
        case .low: return "НИЗ"
        case .mid: return "СЕРЕД"
        case .high: return "ВЕРХ"
        }
    }
}

final class FXEngine {
    // Mixer.
    var trim = 1.0              // 0...2
    var low = 1.0               // 0...2, isolator bands
    var mid = 1.0
    var high = 1.0
    var colorFilter = 0.0       // -1 ... +1, центр = выключено
    var colorKind: ColorFX = .filter

    // Beat effect.
    var kind: FXKind = .echo
    var on = false
    var depth = 0.5             // 0...1, сила эффекта: обратная связь, хвост, глубина
    var mix = 0.9               // 0...1, сколько эффекта слышно
    var band: FXBand = .all
    var beats = 1.0             // beat multiple of the effect time
    var beatSeconds = 0.5       // one beat of the playing track, in seconds

    /// Lit for the screen: how hard the effect is working right now.
    private(set) var meter = 0.0

    private var rate = 44_100.0
    private var ready = false

    private var isoL = Isolator(), isoR = Isolator()
    private var splitL = Isolator(), splitR = Isolator()
    private var dubL: DelayLine?, dubR: DelayLine?
    private var colorVerb: Reverb?
    private var dubFbL = 0.0, dubFbR = 0.0
    private var crushPhase = 0.0
    private var heldL = 0.0, heldR = 0.0
    private var noiseState: UInt32 = 0x1234_5678
    private var colorAmount = Smoothed(0)
    private var filterL = SVF(), filterR = SVF()
    private var delayL: DelayLine?, delayR: DelayLine?
    private var spiralL: DelayLine?, spiralR: DelayLine?
    private var flangeL: DelayLine?, flangeR: DelayLine?
    private var captureL: DelayLine?, captureR: DelayLine?
    private var reverb: Reverb?
    private var phaserL = [Allpass1](repeating: Allpass1(), count: 6)
    private var phaserR = [Allpass1](repeating: Allpass1(), count: 6)

    private var lfoPhase = 0.0
    private var gatePhase = 0.0
    private var gateGain = Smoothed(1)
    private var wetAmount = Smoothed(0)
    private var cutoff = Smoothed(0)
    private var spiralTime = 0.0
    private var rollPhase = 0.0
    private var rollLength = 0.0
    private var engaged = false
    private var feedbackL = 0.0, feedbackR = 0.0

    func prepare(rate: Double) {
        self.rate = rate
        let fourBeats = Int(rate * 4) + 64
        delayL = DelayLine(maxFrames: fourBeats)
        delayR = DelayLine(maxFrames: fourBeats)
        spiralL = DelayLine(maxFrames: fourBeats)
        spiralR = DelayLine(maxFrames: fourBeats)
        flangeL = DelayLine(maxFrames: Int(rate * 0.05) + 64)
        flangeR = DelayLine(maxFrames: Int(rate * 0.05) + 64)
        captureL = DelayLine(maxFrames: Int(rate * 9))
        captureR = DelayLine(maxFrames: Int(rate * 9))
        reverb = Reverb(rate: rate)
        dubL = DelayLine(maxFrames: Int(rate) + 64)
        dubR = DelayLine(maxFrames: Int(rate) + 64)
        colorVerb = Reverb(rate: rate)
        colorAmount = Smoothed(0, ms: 20, rate: rate)
        isoL.prepare(rate: rate)
        isoR.prepare(rate: rate)
        splitL.prepare(rate: rate)
        splitR.prepare(rate: rate)
        gateGain = Smoothed(1, ms: 4, rate: rate)
        wetAmount = Smoothed(0, ms: 25, rate: rate)
        cutoff = Smoothed(0, ms: 30, rate: rate)
        ready = true
    }

    /// Called when the effect is switched on, to start it from a clean state.
    private func engage() {
        engaged = true
        lfoPhase = 0
        gatePhase = 0
        spiralTime = min(max(beats * beatSeconds, 0.02), 3.9) * rate
        rollLength = min(max(beats * beatSeconds, 0.03), 4) * rate
        rollPhase = 0
        feedbackL = 0; feedbackR = 0
        if kind == .roll || kind == .reverb || kind == .spiral {
            reverb?.clear()
        }
    }

    private func disengage() {
        engaged = false
    }

    // MARK: Audio thread

    func process(_ l: UnsafeMutablePointer<Float>, _ r: UnsafeMutablePointer<Float>, count: Int) {
        guard ready,
              let delayL, let delayR, let spiralL, let spiralR,
              let flangeL, let flangeR, let captureL, let captureR, let reverb,
              let dubL, let dubR, let colorVerb
        else { return }

        let active = on && !kind.isTransport
        if active != engaged { active ? engage() : disengage() }

        let kind = self.kind
        let depth = min(max(self.depth, 0), 1)
        let beat = min(max(beatSeconds, 0.05), 4)
        let beats = min(max(self.beats, 0.03125), 8)
        let periodFrames = min(max(beat * beats * rate, 32), rate * 3.9)
        let targetWet = active ? min(max(mix, 0), 1) : 0
        let band = self.band
        let lowG = min(max(low, 0), 2), midG = min(max(mid, 0), 2), highG = min(max(high, 0), 2)
        let trimG = min(max(trim, 0), 2)
        let color = min(max(colorFilter, -1), 1)
        let strength = abs(color)
        let colouring = strength > 0.02
        let colorKind = self.colorKind
        // Ручка идёт по логарифму 40 Гц…18 кГц, как на DJM.
        let colorTarget: Double = color >= 0
            ? 40 * pow(450, color)              // вправо поднимается срез низа
            : 18_000 * pow(1 / 450.0, -color)   // влево опускается срез верха
        let sweepTarget = 120 * pow(60.0, (color + 1) / 2)   // 120 Гц … 7 кГц
        let q = 0.7 + strength * 1.6
        // Частота выборки для CRUSH: от честной до полутора килогерц.
        let crushStep = pow(0.03, strength)
        let crushLevels = pow(2.0, 12 - 10 * strength)
        let dubTime = min(max(beat * (color >= 0 ? 0.75 : 0.5), 0.05), 0.95) * rate
        colorVerb.size = color >= 0 ? 0.55 + 0.4 * strength : 0.3 + 0.3 * strength
        colorVerb.damping = 0.5 - 0.25 * strength
        var work = 0.0

        // LFO and gate speeds, per sample.
        let lfoStep = 1 / periodFrames
        let roll = kind == .roll
        if roll { rollLength = min(max(periodFrames, 32), rate * 3.9) }

        for i in 0..<count {
            var dl = Double(l[i]) * trimG
            var dr = Double(r[i]) * trimG

            // Isolator.
            if lowG != 1 || midG != 1 || highG != 1 {
                dl = isoL.process(dl, low: lowG, mid: midG, high: highG)
                dr = isoR.process(dr, low: lowG, mid: midG, high: highG)
            } else {
                _ = isoL.process(dl, low: 1, mid: 1, high: 1)   // keep states warm
                _ = isoR.process(dr, low: 1, mid: 1, high: 1)
            }

            // Цветной эффект: всегда до бит-эффекта, как канальная ручка на пульте.
            let amount = colorAmount.next(colouring ? strength : 0)
            if amount > 0.001 {
                switch colorKind {
                case .filter:
                    let fc = cutoff.next(colorTarget)
                    filterL.set(cutoff: fc, q: q, rate: rate)
                    filterR.set(cutoff: fc, q: q, rate: rate)
                    let (loL, _, hiL) = filterL.process(dl)
                    let (loR, _, hiR) = filterR.process(dr)
                    dl = color >= 0 ? hiL : loL
                    dr = color >= 0 ? hiR : loR

                case .sweep:
                    let fc = cutoff.next(sweepTarget)
                    let sq = 1.8 + amount * 3.5
                    filterL.set(cutoff: fc, q: sq, rate: rate)
                    filterR.set(cutoff: fc, q: sq, rate: rate)
                    let (_, bl, _) = filterL.process(dl)
                    let (_, br, _) = filterR.process(dr)
                    dl = dl * (1 - amount) + bl * amount * 1.5
                    dr = dr * (1 - amount) + br * amount * 1.5

                case .crush:
                    // Влево грубеет частота выборки, вправо — разрядность.
                    if color < 0 {
                        crushPhase += crushStep
                        if crushPhase >= 1 { crushPhase -= 1; heldL = dl; heldR = dr }
                    } else {
                        heldL = (dl * crushLevels).rounded() / crushLevels
                        heldR = (dr * crushLevels).rounded() / crushLevels
                    }
                    dl = dl * (1 - amount) + heldL * amount
                    dr = dr * (1 - amount) + heldR * amount

                case .dubEcho:
                    let tapL = Double(dubL.read(dubTime))
                    let tapR = Double(dubR.read(dubTime))
                    // Хвост темнеет с каждым повтором: однополюсный фильтр в петле.
                    // Вправо хвост ярче и длиннее, влево — глуше и короче.
                    let tone = color >= 0 ? 0.6 : 0.22
                    dubFbL += (tapL - dubFbL) * tone
                    dubFbR += (tapR - dubFbR) * tone
                    let fb = 0.3 + 0.55 * amount
                    dubL.write(Float(dl + dubFbL * fb))
                    dubR.write(Float(dr + dubFbR * fb))
                    dl += tapL * amount
                    dr += tapR * amount

                case .noise:
                    noiseState ^= noiseState << 13
                    noiseState ^= noiseState >> 17
                    noiseState ^= noiseState << 5
                    let white = Double(Int32(bitPattern: noiseState)) / 2_147_483_648.0
                    let fc = cutoff.next(color >= 0 ? 4_000 + 8_000 * strength : 180 + 600 * strength)
                    filterL.set(cutoff: fc, q: 1.2, rate: rate)
                    let (lo, _, hi) = filterL.process(white)
                    let n = (color >= 0 ? hi : lo) * amount * 0.3
                    dl += n
                    dr += n

                case .space:
                    let (wl, wr) = colorVerb.process(dl, dr)
                    dl = dl * (1 - amount * 0.3) + wl * amount * 2.0
                    dr = dr * (1 - amount * 0.3) + wr * amount * 2.0
                }
            } else {
                _ = cutoff.next(colorTarget)
                dubFbL = 0; dubFbR = 0
            }

            // Эффект только по одной полосе: остальное пойдёт мимо и
            // вернётся в сумму нетронутым.
            var restL = 0.0, restR = 0.0
            if band != .all {
                let a = splitL.split(dl), b = splitR.split(dr)
                switch band {
                case .low:  dl = a.low;  restL = a.mid + a.high
                            dr = b.low;  restR = b.mid + b.high
                case .mid:  dl = a.mid;  restL = a.low + a.high
                            dr = b.mid;  restR = b.low + b.high
                case .high: dl = a.high; restL = a.low + a.mid
                            dr = b.high; restR = b.low + b.mid
                case .all:  break
                }
            }

            let wet = wetAmount.next(targetWet)
            var outL = dl, outR = dr

            if wet > 0.0005 || engaged {
                switch kind {
                case .echo, .delay, .pingPong:
                    let feedback: Double
                    switch kind {
                    case .delay: feedback = 0.1 * depth
                    case .echo: feedback = 0.25 + 0.6 * depth
                    default: feedback = 0.2 + 0.65 * depth
                    }
                    let tapL = Double(delayL.read(periodFrames))
                    let tapR = Double(delayR.read(kind == .pingPong ? periodFrames * 0.5 : periodFrames))
                    if kind == .pingPong {
                        delayL.write(Float(dl + tapR * feedback))
                        delayR.write(Float(dr + tapL * feedback))
                    } else {
                        delayL.write(Float(dl + tapL * feedback))
                        delayR.write(Float(dr + tapR * feedback))
                    }
                    outL = dl + tapL * wet
                    outR = dr + tapR * wet
                    work = max(work, abs(tapL) * wet)

                case .reverb:
                    reverb.size = 0.45 + 0.5 * depth
                    reverb.damping = 0.45 - 0.3 * depth
                    let (wl, wr) = reverb.process(dl, dr)
                    outL = dl + wl * wet * 2.2
                    outR = dr + wr * wet * 2.2
                    work = max(work, abs(wl) * wet * 2.2)

                case .spiral:
                    // A delay whose time keeps shrinking: every repeat comes
                    // back a little higher, which is the spiral.
                    spiralTime = max(spiralTime * (1 - 0.000012 * (0.3 + depth)), 0.01 * rate)
                    let feedback = 0.45 + 0.45 * depth
                    let tapL = Double(spiralL.read(spiralTime))
                    let tapR = Double(spiralR.read(spiralTime))
                    let (wl, wr) = reverb.process(tapL, tapR)
                    spiralL.write(Float(dl + (tapL * 0.6 + wl * 1.6) * feedback))
                    spiralR.write(Float(dr + (tapR * 0.6 + wr * 1.6) * feedback))
                    outL = dl + (tapL + wl * 1.4) * wet
                    outR = dr + (tapR + wr * 1.4) * wet
                    work = max(work, abs(tapL) * wet)

                case .flanger, .phaser:
                    lfoPhase += lfoStep
                    if lfoPhase >= 1 { lfoPhase -= 1 }
                    let lfo = 0.5 - 0.5 * cos(2 * Double.pi * lfoPhase)
                    if kind == .flanger {
                        let time = (0.0004 + 0.0065 * lfo) * rate
                        let feedback = 0.3 + 0.35 * depth
                        let tapL = Double(flangeL.read(time))
                        let tapR = Double(flangeR.read(time))
                        flangeL.write(Float(dl + tapL * feedback))
                        flangeR.write(Float(dr + tapR * feedback))
                        outL = dl * (1 - wet * 0.5) + tapL * wet * 0.85
                        outR = dr * (1 - wet * 0.5) + tapR * wet * 0.85
                        work = max(work, abs(tapL) * wet)
                    } else {
                        let f = 180 * pow(14.0, lfo)
                        let g = tan(Double.pi * min(f, rate * 0.45) / rate)
                        let c = (1 - g) / (1 + g)
                        var pl = dl + feedbackL * (0.2 + 0.5 * depth)
                        var pr = dr + feedbackR * (0.2 + 0.5 * depth)
                        for s in 0..<6 {
                            pl = phaserL[s].process(pl, c)
                            pr = phaserR[s].process(pr, c)
                        }
                        feedbackL = pl; feedbackR = pr
                        outL = dl * (1 - wet * 0.5) + pl * wet
                        outR = dr * (1 - wet * 0.5) + pr * wet
                        work = max(work, abs(pl) * wet)
                    }

                case .trans:
                    gatePhase += lfoStep
                    if gatePhase >= 1 { gatePhase -= 1 }
                    let open = gatePhase < 0.5 ? 1.0 : 1 - depth
                    let g = gateGain.next(open)
                    outL = dl * g
                    outR = dr * g
                    work = max(work, (1 - g) * depth)

                case .roll:
                    // While rolling nothing new is written, so the captured
                    // bar stays frozen and loops cleanly.
                    let back = rollLength - rollPhase
                    let tapL = Double(captureL.read(back))
                    let tapR = Double(captureR.read(back))
                    rollPhase += 1
                    if rollPhase >= rollLength { rollPhase = 0 }
                    outL = dl * (1 - wet) + tapL * wet
                    outR = dr * (1 - wet) + tapR * wet
                    work = max(work, abs(tapL) * wet)

                case .helix:
                    // Layers: what comes back is written in again, so the
                    // loop thickens for as long as the effect is held.
                    let tapL = Double(captureL.read(periodFrames))
                    let tapR = Double(captureR.read(periodFrames))
                    captureL.write(Float(dl + tapL * (0.55 + 0.44 * depth)))
                    captureR.write(Float(dr + tapR * (0.55 + 0.44 * depth)))
                    outL = dl + tapL * wet
                    outR = dr + tapR * wet
                    work = max(work, abs(tapL) * wet)

                case .brake:
                    break
                }
            }

            // The capture ring follows the dry signal, except while rolling
            // (frozen) and in helix (which writes its own feedback).
            if !(roll && engaged) && kind != .helix {
                captureL.write(Float(dl))
                captureR.write(Float(dr))
            }

            l[i] = Float(softClip(outL + restL))
            r[i] = Float(softClip(outR + restR))
        }

        meter = min(1, work)
    }

    func reset() {
        isoL.reset(); isoR.reset()
        splitL.reset(); splitR.reset()
        filterL.reset(); filterR.reset()
        delayL?.clear(); delayR?.clear()
        dubL?.clear(); dubR?.clear()
        colorVerb?.clear()
        dubFbL = 0; dubFbR = 0; heldL = 0; heldR = 0
        spiralL?.clear(); spiralR?.clear()
        flangeL?.clear(); flangeR?.clear()
        captureL?.clear(); captureR?.clear()
        reverb?.clear()
        for i in phaserL.indices { phaserL[i].reset(); phaserR[i].reset() }
        feedbackL = 0; feedbackR = 0
    }
}
