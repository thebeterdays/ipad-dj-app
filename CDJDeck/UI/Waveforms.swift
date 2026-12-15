import SwiftUI

extension Theme {
    /// Палитра и шрифты для отрисовки волн (`WaveDraw.swift`).
    var waveStyle: WaveStyle {
        WaveStyle(bg: waveBg, dim: waveDim, ink: waveInk,
                  low: bandLow, mid: bandMid, high: bandHigh,
                  accent: orange, grid: cyan, loop: lime,
                  cue: yellow, cueColors: cueColors, labelInk: ink,
                  numberFont: .latin(dotted ? 11 : 9), labelFont: .latin(11),
                  dotted: dotted, playhead: playhead)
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
/// Позиция читается прямо из `DeckCore`, то есть из часов аудиопотока, а не
/// из копии в модели: копия обновляется 30 раз в секунду и отстаёт.
/// Перерисовку ведут два источника сразу, и это сознательно: свой таймер
/// экрана, пока дека играет, и обычные публикации модели. `.equatable()`
/// здесь был ошибкой — он отсекал перерисовку всего слоя вместе с кадрами
/// таймера, и волна стояла, пока не нажмёшь стоп.
struct ZoomWave: View {
    @EnvironmentObject var model: DeckModel
    @EnvironmentObject var settings: Settings
    @Environment(\.theme) var t
    let seconds: Double

    private var input: ZoomInput {
        ZoomInput(peaks: model.peaks,
                  low: model.lowPeaks, mid: model.midPeaks, high: model.highPeaks,
                  peakBin: TrackLoader.peakBin,
                  position: model.core.position,
                  rate: model.fileRate,
                  seconds: seconds,
                  beatFrames: model.beatFrames,
                  firstBeat: model.firstBeat,
                  cue: model.cuePoint,
                  hotCues: model.hotCues,
                  loopIn: model.loopIn, loopOut: model.loopOut,
                  loopOn: model.loopOn,
                  columnWidth: columnWidth(settings.waveDetail),
                  beatsPerSquare: 4 * max(1, settings.squareBars))
    }

    var body: some View {
        let live = model.playing || model.touched || model.loading
        let style = t.waveStyle
        let core = model.core
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: !live)) { _ in
            Canvas { ctx, size in
                var w = input
                w.position = core.position
                drawZoomWave(&ctx, size: size, w, style)
            }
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
