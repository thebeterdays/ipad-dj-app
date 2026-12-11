import SwiftUI

extension Theme {
    /// Палитра и шрифты для отрисовки волн (`WaveDraw.swift`).
    var waveStyle: WaveStyle {
        WaveStyle(bg: waveBg, dim: waveDim, ink: waveInk,
                  low: Theme.bandLow, mid: Theme.bandMid, high: Theme.bandHigh,
                  accent: Theme.orange, grid: Theme.cyan, loop: Theme.lime,
                  cue: Theme.yellow, cueColors: Theme.cueColors, labelInk: Theme.ink,
                  numberFont: .mono(9), labelFont: .ui(11))
    }
}

/// Ширина столбика волны: чем шире, тем меньше фигур на кадр.
private func columnWidth(_ detail: Int) -> CGFloat {
    switch detail {
    case 2: return 2.5
    case 1: return 4
    default: return 6
    }
}

/// Волна вокруг текущей позиции. Вся отрисовка — в `drawZoomWave`.
///
/// Позиция читается прямо из `DeckCore`, то есть из часов аудиопотока, а
/// рисует слой по своему таймеру экрана. Раньше волна ехала рывками по
/// публикациям модели 30 раз в секунду: между ними она стояла, а потом
/// прыгала. Сам слой `Equatable`, так что обновления модели его больше не
/// дёргают — он перерисовывается только по своим часам.
struct ZoomWave: View {
    @EnvironmentObject var model: DeckModel
    @EnvironmentObject var settings: Settings
    @Environment(\.theme) var t
    let seconds: Double

    var body: some View {
        ZoomWaveLayer(core: model.core,
                      token: model.waveToken,
                      live: model.playing || model.touched || model.loading,
                      seconds: seconds,
                      input: ZoomInput(peaks: model.peaks,
                                       low: model.lowPeaks, mid: model.midPeaks, high: model.highPeaks,
                                       peakBin: TrackLoader.peakBin,
                                       position: 0,
                                       rate: model.fileRate,
                                       seconds: seconds,
                                       beatFrames: model.beatFrames,
                                       firstBeat: model.firstBeat,
                                       cue: model.cuePoint,
                                       hotCues: model.hotCues,
                                       loopIn: model.loopIn, loopOut: model.loopOut,
                                       loopOn: model.loopOn,
                                       columnWidth: columnWidth(settings.waveDetail),
                                       beatsPerSquare: 4 * max(1, settings.squareBars)),
                      style: t.waveStyle)
            .equatable()
    }
}

private struct ZoomWaveLayer: View, Equatable {
    let core: DeckCore
    let token: Int
    let live: Bool
    let seconds: Double
    let input: ZoomInput
    let style: WaveStyle

    /// Позиция сознательно не сравнивается: её слой берёт сам, каждый кадр.
    static func == (a: ZoomWaveLayer, b: ZoomWaveLayer) -> Bool {
        a.token == b.token && a.live == b.live && a.seconds == b.seconds
            && a.style.bg == b.style.bg && a.style.ink == b.style.ink
            && a.input.rate == b.input.rate
            && a.input.beatFrames == b.input.beatFrames
            && a.input.firstBeat == b.input.firstBeat
            && a.input.cue == b.input.cue
            && a.input.hotCues == b.input.hotCues
            && a.input.loopIn == b.input.loopIn
            && a.input.loopOut == b.input.loopOut
            && a.input.loopOn == b.input.loopOn
            && a.input.columnWidth == b.input.columnWidth
            && a.input.beatsPerSquare == b.input.beatsPerSquare
    }

    var body: some View {
        if live {
            TimelineView(.animation) { _ in canvas }
        } else {
            TimelineView(.periodic(from: .now, by: 1.0 / 20)) { _ in canvas }
        }
    }

    private var canvas: some View {
        Canvas { ctx, size in
            var w = input
            w.position = core.position
            drawZoomWave(&ctx, size: size, w, style)
        }
    }
}

/// Весь трек одной полосой. Тап или протяжка — перемотка.
///
/// Рисунок трека не меняется, пока трек тот же, поэтому он в своём слое и
/// перерисовывается один раз на трек; 30 раз в секунду двигаются только
/// бегунок и затемнение сыгранного.
struct OverviewWave: View {
    @EnvironmentObject var model: DeckModel
    @Environment(\.theme) var t

    var body: some View {
        GeometryReader { geo in
            ZStack {
                OverviewBars(token: model.waveToken,
                             input: OverviewInput(bars: model.overview,
                                                  low: model.overviewLow,
                                                  high: model.overviewHigh),
                             style: t.waveStyle)
                    .equatable()
                OverviewMarks(progress: model.totalFrames > 0
                                ? model.positionFrames / model.totalFrames : 0,
                              total: model.totalFrames,
                              loopIn: model.loopIn, loopOut: model.loopOut,
                              cues: model.hotCues,
                              style: t.waveStyle)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                model.seek(fraction: Double(value.location.x / geo.size.width))
            })
        }
    }
}

/// Статичный слой обзора. Пока `token` тот же, SwiftUI пропускает перерисовку.
private struct OverviewBars: View, Equatable {
    let token: Int
    let input: OverviewInput
    let style: WaveStyle

    static func == (a: OverviewBars, b: OverviewBars) -> Bool {
        a.token == b.token && a.style.ink == b.style.ink && a.style.bg == b.style.bg
    }

    var body: some View {
        Canvas { ctx, size in
            drawOverviewBars(&ctx, size: size, input, style)
        }
    }
}

/// Подвижный слой обзора: дешёвый, десяток фигур.
private struct OverviewMarks: View {
    let progress: Double
    let total: Double
    let loopIn: Double
    let loopOut: Double
    let cues: [Double?]
    let style: WaveStyle

    var body: some View {
        Canvas { ctx, size in
            drawOverviewMarks(&ctx, size: size, progress: progress, total: total,
                              loopIn: loopIn, loopOut: loopOut, cues: cues, style)
        }
    }
}
