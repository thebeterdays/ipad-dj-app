// Рендер волн в PNG на Mac: та же функция отрисовки, что и в приложении,
// синтетический трек вместо файла. Нужно, чтобы видеть геометрию, не ставя
// сборку на iPad.
//
//   swiftc -o /tmp/wave-preview scripts/wave-preview.swift CDJDeck/UI/WaveDraw.swift
//   /tmp/wave-preview /tmp/wave.png
//
import SwiftUI
import ImageIO
import UniformTypeIdentifiers

private func rgb(_ hex: UInt32) -> Color {
    Color(red: Double((hex >> 16) & 0xFF) / 255,
          green: Double((hex >> 8) & 0xFF) / 255,
          blue: Double(hex & 0xFF) / 255)
}

private func style(dark: Bool) -> WaveStyle {
    WaveStyle(bg: dark ? rgb(0x15161A) : rgb(0xF2EFE6),
              dim: dark ? rgb(0x6B6E78) : rgb(0x9A978C),
              ink: dark ? rgb(0xE8E6DF) : rgb(0x2B2B28),
              low: rgb(0xFF7A33), mid: rgb(0xC6F135), high: rgb(0x6ED8F0),
              accent: rgb(0xFF5A1F), grid: rgb(0x2EC4E6), loop: rgb(0xC6F135),
              cue: rgb(0xFFC21A),
              cueColors: [rgb(0xFF5A1F), rgb(0x2D5BFF), rgb(0x2B2B28), rgb(0xC6F135),
                          rgb(0xFFC21A), rgb(0xFF6FB5), rgb(0x2EC4E6), rgb(0x6D3FE0)],
              labelInk: rgb(0x151515),
              numberFont: .system(size: 9, design: .monospaced),
              labelFont: .system(size: 11, weight: .bold))
}

/// Трек на 2 минуты, 128 BPM: бочка на каждую четверть, бас, хэты по восьмым,
/// снэр на 2 и 4, громкость по аранжировке.
private struct Fake {
    let rate = 44_100.0
    let bpm = 128.0
    var beatFrames: Double { rate * 60 / bpm }
    let seconds = 120.0
    let bin = 256

    func bands() -> (all: [Float], low: [Float], mid: [Float], high: [Float]) {
        let count = Int(seconds * rate) / bin
        var all = [Float](), low = [Float](), mid = [Float](), high = [Float]()
        all.reserveCapacity(count)
        for b in 0..<count {
            let t = Double(b * bin) / rate
            let beat = t / (60 / bpm)
            let phase = beat - floor(beat)
            let arrangement = min(1, 0.35 + 0.65 * sin(t / seconds * .pi * 1.4))
            let kick = exp(-phase * 14) * 0.95
            let bass = 0.35 + 0.1 * sin(beat * .pi / 2)
            let snare = (floor(beat).truncatingRemainder(dividingBy: 2) == 1)
                ? exp(-phase * 10) * 0.6 : 0.12
            let hat = (phase > 0.48 && phase < 0.56) ? 0.5 : 0.14
            let l = Float(max(0, (kick + bass) * arrangement))
            let m = Float(max(0, (snare + 0.18) * arrangement))
            let h = Float(max(0, (hat + 0.1) * arrangement))
            low.append(min(1, l)); mid.append(min(1, m)); high.append(min(1, h))
            all.append(min(1, max(l, max(m, h))))
        }
        return (all, low, mid, high)
    }

    func overview() -> OverviewInput {
        let bars = 600
        var all = [Float](), low = [Float](), high = [Float]()
        for i in 0..<bars {
            let x = Double(i) / Double(bars)
            let section = sin(x * .pi * 5) * 0.3 + 0.6
            let drop = x > 0.3 && x < 0.75 ? 1.0 : 0.6
            let v = min(1, section * drop)
            all.append(Float(v))
            low.append(Float(v * 0.7))
            high.append(Float(v * 0.4))
        }
        return OverviewInput(bars: all, low: low, high: high)
    }
}

@main
struct WavePreview {
    @MainActor static func main() {
        let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "/tmp/wave.png"
        let fake = Fake()
        let (all, low, mid, high) = fake.bands()
        let position = 28.0 * fake.rate              // 28-я секунда

        func zoom(seconds: Double, squareBars: Int, column: CGFloat) -> ZoomInput {
            ZoomInput(peaks: all, low: low, mid: mid, high: high, peakBin: fake.bin,
                      position: position, rate: fake.rate, seconds: seconds,
                      beatFrames: fake.beatFrames, firstBeat: 0,
                      cue: 24 * fake.rate,
                      hotCues: [26 * fake.rate, nil, 31 * fake.rate, nil, nil, nil, nil, nil],
                      loopIn: 29.5 * fake.rate, loopOut: 31.375 * fake.rate, loopOn: true,
                      columnWidth: column, beatsPerSquare: 4 * squareBars)
        }

        func wave(_ input: ZoomInput, _ s: WaveStyle) -> some View {
            Canvas { ctx, size in drawZoomWave(&ctx, size: size, input, s) }
                .frame(width: 700, height: 204)
        }

        let dark = style(dark: true), light = style(dark: false)
        let over = fake.overview()

        let sheet = VStack(alignment: .leading, spacing: 10) {
            Text("тёмная, 8 с, «проще» (6 pt), квадрат = 4 такта")
                .font(.system(size: 11)).foregroundColor(.white)
            wave(zoom(seconds: 8, squareBars: 4, column: 6), dark)
            Text("тёмная, 32 с, квадрат = 8 тактов")
                .font(.system(size: 11)).foregroundColor(.white)
            wave(zoom(seconds: 32, squareBars: 8, column: 6), dark)
            Text("светлая, 8 с, «подробно» (2.5 pt)")
                .font(.system(size: 11)).foregroundColor(.white)
            wave(zoom(seconds: 8, squareBars: 4, column: 2.5), light)
            Text("обзор трека (тёмная)")
                .font(.system(size: 11)).foregroundColor(.white)
            ZStack {
                Canvas { ctx, size in drawOverviewBars(&ctx, size: size, over, dark) }
                Canvas { ctx, size in
                    drawOverviewMarks(&ctx, size: size, progress: 28.0 / 120,
                                      total: fake.seconds * fake.rate,
                                      loopIn: 29.5 * fake.rate, loopOut: 31.375 * fake.rate,
                                      cues: [26 * fake.rate, nil, 31 * fake.rate,
                                             nil, nil, nil, nil, nil],
                                      dark)
                }
            }
            .frame(width: 700, height: 54)
            .background(style(dark: true).bg)
        }
        .padding(14)
        .background(Color(red: 0.07, green: 0.07, blue: 0.08))

        let renderer = ImageRenderer(content: sheet)
        renderer.scale = 2
        guard let image = renderer.cgImage else {
            FileHandle.standardError.write(Data("не удалось отрендерить\n".utf8))
            exit(1)
        }
        let url = URL(fileURLWithPath: out)
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            exit(1)
        }
        CGImageDestinationAddImage(dest, image, nil)
        CGImageDestinationFinalize(dest)
        print("готово: \(out)")
    }
}
