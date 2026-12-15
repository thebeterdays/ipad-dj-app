import SwiftUI

extension Theme {
    /// Палитра и шрифты для отрисовки волн (`WaveDraw.swift`).
    /// Настройки накладываются поверх в `styled(by:)`.
    var waveStyle: WaveStyle {
        WaveStyle(bg: panel, dim: off, ink: strong,
                  low: strong, mid: dim, high: edge,
                  accent: strong, grid: edge, loop: strong,
                  cue: accent, cueColors: Array(repeating: strong, count: 8),
                  labelInk: onFill,
                  numberFont: .latin(10), labelFont: .latin(10),
                  dotted: true, playhead: accent)
    }
}

extension WaveStyle {
    /// Рисунок волны, позиция бегунка и номера тактов — из настроек.
    func styled(by settings: Settings) -> WaveStyle {
        var style = self
        style.dotted = settings.waveStyle == 0
        style.bands = settings.waveStyle == 2
        style.head = CGFloat(settings.playheadAt)
        style.barNumbers = settings.barNumbers
        return style
    }
}

/// Ширина столбика волны: чем шире, тем меньше фигур на кадр.
private func columnWidth(_ detail: Int) -> CGFloat {
    // Точкам нужен шаг: тоньше 5.5 пикселей они сливаются в штрихи и
    // волна перестаёт быть точечной — ровно это и било по макету.
    switch detail {
    case 2: return 5.5
    case 1: return 7
    default: return 9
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
        let style = t.waveStyle.styled(by: settings)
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
    @EnvironmentObject var settings: Settings
    @Environment(\.theme) var t

    var body: some View {
        GeometryReader { geo in
            ZStack {
                OverviewBars(token: model.waveToken,
                             input: OverviewInput(bars: model.overview,
                                                  low: model.overviewLow,
                                                  high: model.overviewHigh),
                             style: t.waveStyle.styled(by: settings))
                    .equatable()
                OverviewMarks(progress: model.totalFrames > 0
                                ? model.positionFrames / model.totalFrames : 0,
                              total: model.totalFrames,
                              loopIn: model.loopIn, loopOut: model.loopOut,
                              cues: model.hotCues,
                              style: t.waveStyle.styled(by: settings))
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
            && a.style.dotted == b.style.dotted && a.style.bands == b.style.bands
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
