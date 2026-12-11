import AVFoundation
import Accelerate
import Foundation

/// A track decoded into memory, with everything the screen needs to draw it.
struct TrackData {
    let left: UnsafeMutablePointer<Float>
    let right: UnsafeMutablePointer<Float>      // same pointer as left for mono files
    let frames: Int
    let rate: Double

    let title: String
    let artist: String
    let format: String

    /// One value per `TrackLoader.peakBin` frames, 0...1.
    let peaks: [Float]
    let lowPeaks: [Float]
    let midPeaks: [Float]
    let highPeaks: [Float]

    /// The whole track squeezed into `TrackLoader.overviewBars` bars.
    let overview: [Float]
    let overviewLow: [Float]
    let overviewHigh: [Float]

    let bpm: Double
    let firstBeat: Double
    let confidence: Double

    /// Обложка из тегов файла. Читается здесь же, пока доступ к файлу открыт:
    /// отдельный читатель отбирал бы доступ у загрузчика на полпути.
    let artwork: Data?

    var duration: Double { rate > 0 ? Double(frames) / rate : 0 }

    func release() {
        if right != left { right.deallocate() }
        left.deallocate()
    }
}

enum TrackLoadError: LocalizedError {
    case unreadable(String)
    case tooLong(Double)
    case protected

    var errorDescription: String? {
        switch self {
        case .unreadable(let why): return "Не открылся файл: \(why)"
        case .tooLong(let minutes): return String(format: "Трек длиннее %.0f минут: не влезет в память", minutes)
        case .protected: return "Трек защищён DRM (Apple Music по подписке): звук из него прочитать нельзя"
        }
    }
}

enum TrackLoader {
    /// Frames per waveform bin.
    static let peakBin = 256
    /// Bars in the whole-track overview.
    static let overviewBars = 600
    /// Anything longer would eat more memory than an old iPad has.
    static let maxMinutes = 20.0

    static func load(url: URL, title: String?, artist: String?, analyse: Bool = true) throws -> TrackData {
        let file: AVAudioFile
        do {
            file = try AVAudioFile(forReading: url)
        } catch {
            // A DRM asset fails right here; the message would be cryptic.
            if (error as NSError).code == -11829 || (error as NSError).code == -11800 {
                throw TrackLoadError.protected
            }
            throw TrackLoadError.unreadable(error.localizedDescription)
        }

        let format = file.processingFormat
        let rate = format.sampleRate
        let total = Int(file.length)
        guard total > 1, rate > 0 else { throw TrackLoadError.unreadable("пустой файл") }
        guard Double(total) / rate <= maxMinutes * 60 else { throw TrackLoadError.tooLong(maxMinutes) }

        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(total)) else {
            throw TrackLoadError.unreadable("не хватило памяти")
        }
        do {
            try file.read(into: buffer)
        } catch {
            throw TrackLoadError.unreadable(error.localizedDescription)
        }
        guard let data = buffer.floatChannelData, buffer.frameLength > 1 else {
            throw TrackLoadError.unreadable("нет звуковых данных")
        }

        let n = Int(buffer.frameLength)
        let left = UnsafeMutablePointer<Float>.allocate(capacity: n)
        left.initialize(from: data[0], count: n)
        var right = left
        if format.channelCount > 1 {
            right = UnsafeMutablePointer<Float>.allocate(capacity: n)
            right.initialize(from: data[1], count: n)
        }

        let waves = waveform(left: left, right: right, frames: n)
        let beat = analyse ? BeatAnalyzer.analyze(mono: left, frames: n, rate: rate) : nil

        let name = title ?? url.deletingPathExtension().lastPathComponent
        let kind = url.pathExtension.isEmpty ? "AUDIO" : url.pathExtension.uppercased()

        return TrackData(
            left: left, right: right, frames: n, rate: rate,
            title: name.isEmpty ? "Без названия" : name,
            artist: artist ?? "",
            format: "\(kind) · \(Int(rate)) Hz · \(format.channelCount > 1 ? "стерео" : "моно")",
            peaks: waves.peaks, lowPeaks: waves.low, midPeaks: waves.mid, highPeaks: waves.high,
            overview: waves.overview, overviewLow: waves.overviewLow, overviewHigh: waves.overviewHigh,
            bpm: beat?.bpm ?? 0, firstBeat: beat?.firstBeat ?? 0, confidence: beat?.confidence ?? 0,
            artwork: artwork(url: url))
    }

    /// Картинка из тегов. Ждём недолго и без неё обходимся: трек важнее.
    private static func artwork(url: URL) -> Data? {
        let asset = AVURLAsset(url: url)
        var result: Data?
        let done = DispatchSemaphore(value: 0)
        Task {
            if let items = try? await asset.load(.commonMetadata) {
                for item in items where item.commonKey == .commonKeyArtwork {
                    if let data = try? await item.load(.dataValue) {
                        result = data
                        break
                    }
                }
            }
            done.signal()
        }
        // Поток фоновый, главный мы не держим. Ждём чуть-чуть: на медленном
        // файле лучше остаться без картинки, чем задержать трек.
        _ = done.wait(timeout: .now() + 1)
        return result
    }

    // MARK: Waveform

    private struct Waves {
        let peaks: [Float], low: [Float], mid: [Float], high: [Float]
        let overview: [Float], overviewLow: [Float], overviewHigh: [Float]
    }

    /// Peaks for the zoomed view plus the energy of three bands, which is
    /// what gives the waveform its colours: bass orange, mids green,
    /// highs white-blue.
    private static func waveform(left: UnsafeMutablePointer<Float>,
                                 right: UnsafeMutablePointer<Float>,
                                 frames n: Int) -> Waves {
        let bins = (n + peakBin - 1) / peakBin
        var peaks = [Float](repeating: 0, count: bins)
        for b in 0..<bins {
            let start = b * peakBin
            let count = min(peakBin, n - start)
            var a: Float = 0, c: Float = 0
            vDSP_maxmgv(left + start, 1, &a, vDSP_Length(count))
            vDSP_maxmgv(right + start, 1, &c, vDSP_Length(count))
            peaks[b] = max(a, c)
        }
        normalise(&peaks)

        // Band energy is measured on a signal thinned four times: plenty for
        // a picture and four times less work on an old iPad.
        let decimation = 4
        let dn = n / decimation
        var low = [Float](repeating: 0, count: bins)
        var mid = [Float](repeating: 0, count: bins)
        var high = [Float](repeating: 0, count: bins)
        if dn > 16 {
            let dRate = 44_100.0 / Double(decimation)   // nominal: only the shape matters
            var lowA = Biquad(), lowB = Biquad()
            var midHi = Biquad(), midLo = Biquad()
            var hiA = Biquad(), hiB = Biquad()
            lowA.lowpass(200, dRate); lowB.lowpass(200, dRate)
            midHi.highpass(200, dRate); midLo.lowpass(2000, dRate)
            hiA.highpass(2000, dRate); hiB.highpass(2000, dRate)

            let perBin = max(1, peakBin / decimation)
            var sl = 0.0, sm = 0.0, sh = 0.0
            var count = 0
            var bin = 0
            for i in 0..<dn {
                let j = i * decimation
                let x = Double((left[j] + right[j]) * 0.5)
                let l = lowB.process(lowA.process(x))
                let m = midLo.process(midHi.process(x))
                let h = hiB.process(hiA.process(x))
                sl += l * l; sm += m * m; sh += h * h
                count += 1
                if count == perBin {
                    if bin < bins {
                        low[bin] = Float(sqrt(sl / Double(count)))
                        mid[bin] = Float(sqrt(sm / Double(count)))
                        high[bin] = Float(sqrt(sh / Double(count)))
                    }
                    bin += 1
                    sl = 0; sm = 0; sh = 0; count = 0
                }
            }
            // One shared scale, so the bands keep their balance.
            var top: Float = 0
            for v in [low, mid, high] {
                var m: Float = 0
                vDSP_maxv(v, 1, &m, vDSP_Length(v.count))
                top = max(top, m)
            }
            if top > 0 {
                var divisor = top
                vDSP_vsdiv(low, 1, &divisor, &low, 1, vDSP_Length(bins))
                vDSP_vsdiv(mid, 1, &divisor, &mid, 1, vDSP_Length(bins))
                vDSP_vsdiv(high, 1, &divisor, &high, 1, vDSP_Length(bins))
            }
        }

        return Waves(peaks: peaks, low: low, mid: mid, high: high,
                     overview: reduce(peaks), overviewLow: reduce(low), overviewHigh: reduce(high))
    }

    private static func normalise(_ v: inout [Float]) {
        var top: Float = 0
        vDSP_maxv(v, 1, &top, vDSP_Length(v.count))
        guard top > 0 else { return }
        var divisor = top
        vDSP_vsdiv(v, 1, &divisor, &v, 1, vDSP_Length(v.count))
    }

    /// Squeezes bins into `overviewBars` bars, keeping the peaks.
    private static func reduce(_ bins: [Float]) -> [Float] {
        guard !bins.isEmpty else { return [] }
        var out = [Float](repeating: 0, count: overviewBars)
        for i in 0..<overviewBars {
            let s = i * bins.count / overviewBars
            let e = max(s + 1, min(bins.count, (i + 1) * bins.count / overviewBars))
            var m: Float = 0
            for b in s..<e { m = max(m, bins[b]) }
            out[i] = m
        }
        return out
    }
}
