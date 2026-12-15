import SwiftUI

/// Рисование волн живёт отдельно от экранов и ничего не знает ни про модель,
/// ни про UIKit: только данные на входе и `GraphicsContext` на выходе.
/// Благодаря этому ту же самую отрисовку можно прогнать на Mac и посмотреть
/// картинку, не ставя приложение на iPad (`scripts/wave-preview.swift`).

struct WaveStyle {
    var bg: Color
    var dim: Color          // слабые линии и сетка
    var ink: Color          // волна без разбора по полосам
    var low: Color
    var mid: Color
    var high: Color
    var accent: Color       // бегунок
    var grid: Color         // линии квадратов
    var loop: Color
    var cue: Color
    var cueColors: [Color]
    var labelInk: Color
    var numberFont: Font
    var labelFont: Font
    /// Волна точками и плоскими столбиками, скобки петли, номера тактов
    /// сверху — как в макете Nothing. Обычная тема рисует залитый профиль.
    var dotted = false
    /// Бегунок отдельным цветом: в Nothing он красный, а заливки чёрно-белые.
    var playhead: Color?
    /// Где стоит бегунок: доля ширины слева. Треть — как на аппарате.
    var head: CGFloat = 1.0 / 3
    /// Номера тактов над волной.
    var barNumbers = true
    /// Разбирать волну по полосам, если анализ их дал.
    var bands = true
}

struct ZoomInput {
    var peaks: [Float] = []
    var low: [Float] = []
    var mid: [Float] = []
    var high: [Float] = []
    var peakBin = 256
    var position = 0.0          // кадры
    var rate = 44_100.0
    var seconds = 8.0           // сколько секунд в ширину
    var beatFrames = 0.0
    var firstBeat = 0.0
    var cue = 0.0
    var hotCues: [Double?] = []
    var loopIn = -1.0
    var loopOut = -1.0
    var loopOn = false
    var columnWidth: CGFloat = 6
    var beatsPerSquare = 16
}

struct OverviewInput {
    var bars: [Float] = []
    var low: [Float] = []
    var high: [Float] = []
}

/// Остаток, который не уходит в минус на отрицательных индексах.
func floorMod(_ a: Int, _ b: Int) -> Int {
    let r = a % b
    return r < 0 ? r + b : r
}

/// Волна вокруг текущей позиции: бегунок стоит на трети ширины.
///
/// Три залитых профиля (низ / середина / верх) вместо сотен отдельных палок —
/// меньше фигур на кадр и спокойнее на глаз. Снизу полоса битов: точка —
/// четверть, квадратик — такт, большой квадрат с номером — начало квадрата;
/// текущая четверть подсвечена. Чётные квадраты залиты фоном, чтобы фразу
/// было видно взглядом, а не счётом.
func drawZoomWave(_ ctx: inout GraphicsContext, size: CGSize, _ w: ZoomInput, _ s: WaveStyle) {
    ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(s.bg))
    guard !w.peaks.isEmpty, w.rate > 0, size.width > 0, size.height > 0 else { return }
    if s.dotted {
        drawDottedWave(&ctx, size: size, w, s)
        return
    }

    let lane: CGFloat = 18                      // полоса битов снизу
    let waveH = size.height - lane
    let middle = waveH / 2
    let head = size.width * min(max(s.head, 0.1), 0.9)
    let perPoint = w.rate * w.seconds / Double(size.width)
    let pos = w.position
    let bin = max(1, w.peakBin)
    let colored = s.bands && w.low.count == w.peaks.count
        && w.mid.count == w.peaks.count
        && w.high.count == w.peaks.count
    let fromFrame = pos - Double(head) * perPoint
    let toFrame = pos + Double(size.width - head) * perPoint
    let xOf: (Double) -> CGFloat = { head + CGFloat(($0 - pos) / perPoint) }

    // Подложка полосы битов.
    ctx.fill(Path(CGRect(x: 0, y: waveH, width: size.width, height: lane)),
             with: .color(s.dim.opacity(0.1)))

    // Сетка считается здесь, а кладётся поверх волны: залитый профиль её прячет.
    var quarters = Path(), bars = Path(), squares = Path()
    var cells = Path(), barCells = Path(), squareCells = Path()
    var liveCell: CGRect?
    var numbers: [(CGFloat, String)] = []
    let cellY = waveH + lane / 2
    let beatsPerSquare = max(4, w.beatsPerSquare)
    let beatPx = CGFloat(w.beatFrames / perPoint)
    let showQuarters = beatPx >= 12          // ближе этого четверти сливаются в кашу
    let showBars = beatPx * 4 >= 16
    if w.beatFrames > 1 {
        var shade = Path(), laneShade = Path()
        let squareWidth = CGFloat(w.beatFrames * Double(beatsPerSquare) / perPoint)
        let currentBeat = Int(floor((pos - w.firstBeat) / w.beatFrames))
        var index = Int(floor((fromFrame - w.firstBeat) / w.beatFrames))
        while true {
            let frame = w.firstBeat + Double(index) * w.beatFrames
            if frame > toFrame { break }
            defer { index += 1 }
            guard frame >= 0 else { continue }
            let cx = xOf(frame)
            let inSquare = floorMod(index, beatsPerSquare)

            if inSquare == 0 {
                let squareIndex = (index - inSquare) / beatsPerSquare
                if floorMod(squareIndex, 2) == 1 {
                    shade.addRect(CGRect(x: cx, y: 0, width: squareWidth, height: waveH))
                    laneShade.addRect(CGRect(x: cx, y: waveH, width: squareWidth, height: lane))
                }
                squares.addRect(CGRect(x: cx - 1, y: 0, width: 2, height: waveH))
                squareCells.addRect(CGRect(x: cx - 5, y: cellY - 5, width: 10, height: 10))
                if s.barNumbers { numbers.append((cx + 8, "\(squareIndex + 1)")) }
            } else if floorMod(index, 4) == 0 {
                bars.addRect(CGRect(x: cx - 0.5, y: 0, width: 1, height: waveH))
                if showBars {
                    barCells.addRect(CGRect(x: cx - 3.5, y: cellY - 3.5, width: 7, height: 7))
                }
            } else if showQuarters {
                quarters.addRect(CGRect(x: cx - 0.5, y: middle - waveH * 0.17,
                                        width: 1, height: waveH * 0.34))
                cells.addRect(CGRect(x: cx - 2, y: cellY - 2, width: 4, height: 4))
            }
            if index == currentBeat {
                liveCell = CGRect(x: cx - 6, y: cellY - 6, width: 12, height: 12)
            }
        }
        ctx.fill(shade, with: .color(s.dim.opacity(0.09)))
        ctx.fill(laneShade, with: .color(s.grid.opacity(0.22)))
    }

    // Петля.
    if w.loopIn >= 0 && w.loopOut > w.loopIn {
        let x0 = xOf(w.loopIn), x1 = xOf(w.loopOut)
        ctx.fill(Path(CGRect(x: x0, y: 0, width: x1 - x0, height: waveH)),
                 with: .color(s.loop.opacity(w.loopOn ? 0.3 : 0.12)))
    }

    // Профиль волны: одна фигура на полосу.
    //
    // Колонки считаются по сетке, привязанной к данным, а не к экрану. Если
    // брать их от пикселей, при движении каждая колонка захватывает то
    // больше, то меньше пиков, и профиль идёт волнами — трек как будто
    // дёргается. С привязкой к бинам колонка всегда держит один и тот же
    // набор пиков, и волна просто едет.
    let limit = middle - 5
    let step = max(1.5, w.columnWidth)
    let binsPerColumn = max(1, Int((Double(step) * perPoint / Double(bin)).rounded()))
    let framesPerColumn = Double(binsPerColumn * bin)
    let colW = CGFloat(framesPerColumn / perPoint)
    let startFrame = (fromFrame / framesPerColumn).rounded(.down) * framesPerColumn
    let columns = Int(size.width / max(0.5, colW)) + 4
    var xs = [CGFloat](), hiH = [CGFloat](), midH = [CGFloat](), lowH = [CGFloat]()
    xs.reserveCapacity(columns); hiH.reserveCapacity(columns)
    midH.reserveCapacity(columns); lowH.reserveCapacity(columns)
    var frame = startFrame
    while true {
        let px = xOf(frame)
        if px > size.width + colW { break }
        var total: Float = 0, l: Float = 0, m: Float = 0, h: Float = 0
        if frame + framesPerColumn > 0 {
            let b0 = max(0, Int(max(0, frame)) / bin)
            let b1 = min(w.peaks.count, b0 + binsPerColumn)
            if b1 > b0 {
                for b in b0..<b1 {
                    total = max(total, w.peaks[b])
                    if colored {
                        l = max(l, w.low[b]); m = max(m, w.mid[b]); h = max(h, w.high[b])
                    }
                }
            }
        }
        let full = CGFloat(total) * limit
        let sum = max(0.0001, l + m + h)
        xs.append(px + colW / 2)
        hiH.append(max(0.7, full))
        midH.append(max(0.7, full * CGFloat((l + m) / sum)))
        lowH.append(max(0.7, full * CGFloat(l / sum)))
        frame += framesPerColumn
    }
    func envelope(_ heights: [CGFloat]) -> Path {
        var p = Path()
        guard heights.count > 1 else { return p }
        p.move(to: CGPoint(x: xs[0], y: middle - heights[0]))
        for i in 1..<heights.count {
            p.addLine(to: CGPoint(x: xs[i], y: middle - heights[i]))
        }
        for i in stride(from: heights.count - 1, through: 0, by: -1) {
            p.addLine(to: CGPoint(x: xs[i], y: middle + heights[i]))
        }
        p.closeSubpath()
        return p
    }
    ctx.fill(envelope(hiH), with: .color(colored ? s.high : s.ink))
    if colored {
        ctx.fill(envelope(midH), with: .color(s.mid))
        ctx.fill(envelope(lowH), with: .color(s.low))
    }

    // Сыгранное гасим одним прямоугольником, а не второй копией волны.
    ctx.fill(Path(CGRect(x: 0, y: 0, width: head, height: waveH)),
             with: .color(s.bg.opacity(0.55)))

    // Сетка поверх волны.
    ctx.fill(quarters, with: .color(s.dim.opacity(0.45)))
    ctx.fill(bars, with: .color(s.ink.opacity(0.4)))
    ctx.fill(squares, with: .color(s.grid.opacity(0.75)))
    if let liveCell {
        ctx.fill(Path(roundedRect: liveCell, cornerRadius: 3), with: .color(s.accent))
    }
    ctx.fill(cells, with: .color(s.dim.opacity(0.6)))
    ctx.fill(barCells, with: .color(s.ink.opacity(0.75)))
    ctx.fill(squareCells, with: .color(s.grid))
    for (x, text) in numbers {
        ctx.draw(Text(text).font(s.numberFont).foregroundColor(s.dim),
                 at: CGPoint(x: x, y: cellY), anchor: .leading)
    }

    // Метка CUE и хот-кью.
    let letters = Array("ABCDEFGH")
    var marks: [(Double, Color, String)] = [(w.cue, s.cue, "CUE")]
    for (i, frame) in w.hotCues.enumerated() {
        if let frame, i < s.cueColors.count, i < letters.count {
            marks.append((frame, s.cueColors[i], String(letters[i])))
        }
    }
    for (frame, color, label) in marks {
        let x = xOf(frame)
        guard x >= -20 && x <= size.width else { continue }
        ctx.fill(Path(CGRect(x: x - 1, y: 0, width: 2, height: waveH)), with: .color(color))
        ctx.fill(Path(roundedRect: CGRect(x: x, y: waveH - 20,
                                          width: label.count > 1 ? 34 : 18, height: 18),
                      cornerRadius: 4), with: .color(color))
        ctx.draw(Text(label).font(s.labelFont).foregroundColor(s.labelInk),
                 at: CGPoint(x: x + (label.count > 1 ? 17 : 9), y: waveH - 11))
    }

    // Бегунок.
    ctx.fill(Path(CGRect(x: head - 1.5, y: 0, width: 3, height: size.height)),
             with: .color(s.accent))
    var arrow = Path()
    arrow.move(to: CGPoint(x: head - 7, y: 0))
    arrow.addLine(to: CGPoint(x: head + 7, y: 0))
    arrow.addLine(to: CGPoint(x: head, y: 10))
    arrow.closeSubpath()
    ctx.fill(arrow, with: .color(s.accent))
}


/// Волна по макету Nothing: плоские столбики из точек, сетка тактов с
/// номерами сверху, скобки петли, квадратики хот-кью снизу, красный бегунок.
///
/// Столбики считаются по той же сетке, привязанной к данным, что и в обычной
/// теме: иначе при движении колонка захватывала бы то больше, то меньше пиков
/// и волна шла бы волнами на месте. Точки привязаны к центру столбика и к
/// средней линии, поэтому едут вместе с волной, а не мерцают на месте.
func drawDottedWave(_ ctx: inout GraphicsContext, size: CGSize, _ w: ZoomInput, _ s: WaveStyle) {
    let top: CGFloat = 18                       // метки: CUE и хот-кью
    let lane: CGFloat = 18                      // ритм-линейка снизу
    let waveTop = top
    let waveH = size.height - top - lane
    let laneY = waveTop + waveH
    let middle = waveTop + waveH / 2
    let head = size.width * min(max(s.head, 0.1), 0.9)
    let perPoint = w.rate * w.seconds / Double(size.width)
    let pos = w.position
    let bin = max(1, w.peakBin)
    let fromFrame = pos - Double(head) * perPoint
    let toFrame = pos + Double(size.width - head) * perPoint
    let xOf: (Double) -> CGFloat = { head + CGFloat(($0 - pos) / perPoint) }

    // Подложка линейки.
    ctx.fill(Path(CGRect(x: 0, y: laneY, width: size.width, height: lane)),
             with: .color(s.dim.opacity(0.35)))

    // Сетка. Квадрат виден заливкой через один и толстой линией, такт —
    // линией потоньше, четверть — короткой засечкой по средней линии.
    // Бледных линий во всю высоту мало: на точечной волне их не видно.
    var quarters = Path(), bars = Path(), squares = Path(), shade = Path()
    var laneDots = Path(), laneBars = Path(), laneSquares = Path()
    var liveMark: CGRect?
    var numbers: [(CGFloat, String)] = []
    let beatPx = CGFloat(w.beatFrames / perPoint)
    let beatsPerSquare = max(4, w.beatsPerSquare)
    let currentBeat = w.beatFrames > 1 ? Int(floor((pos - w.firstBeat) / w.beatFrames)) : .min
    if w.beatFrames > 1 {
        var index = Int(floor((fromFrame - w.firstBeat) / w.beatFrames))
        while true {
            let frame = w.firstBeat + Double(index) * w.beatFrames
            if frame > toFrame { break }
            defer { index += 1 }
            guard frame >= 0 else { continue }
            let cx = xOf(frame)
            let inSquare = floorMod(index, beatsPerSquare)
            let isBar = floorMod(index, 4) == 0
            let laneMid = laneY + lane / 2

            if inSquare == 0 {
                let squareIndex = (index - inSquare) / beatsPerSquare
                let width = CGFloat(w.beatFrames * Double(beatsPerSquare) / perPoint)
                if floorMod(squareIndex, 2) == 1 {
                    shade.addRect(CGRect(x: cx, y: waveTop, width: width, height: waveH))
                }
                squares.addRect(CGRect(x: cx - 1, y: waveTop, width: 2, height: waveH))
                let box = CGRect(x: cx + 1, y: laneY + 2, width: 19, height: lane - 4)
                laneSquares.addRect(box)
                if s.barNumbers, width > 34 {
                    numbers.append((box.midX, "\(squareIndex + 1)"))
                }
            } else if isBar {
                bars.addRect(CGRect(x: cx - 0.75, y: waveTop, width: 1.5, height: waveH))
                laneBars.addRect(CGRect(x: cx - 3, y: laneMid - 3, width: 6, height: 6))
            } else if beatPx >= 8 {
                // Засечки у краёв: в середине их съедает волна.
                quarters.addRect(CGRect(x: cx, y: waveTop, width: 1, height: 7))
                quarters.addRect(CGRect(x: cx, y: laneY - 7, width: 1, height: 7))
                laneDots.addEllipse(in: CGRect(x: cx - 1.4, y: laneMid - 1.4,
                                               width: 2.8, height: 2.8))
            }
            // Текущая доля горит красным: по ней видно, куда идёт счёт.
            if index == currentBeat {
                let w2: CGFloat = inSquare == 0 ? 19 : (isBar ? 8 : 5)
                liveMark = CGRect(x: cx + (inSquare == 0 ? 1 : -w2 / 2), y: laneY + 2,
                                  width: w2, height: lane - 4)
            }
        }
    }
    ctx.fill(shade, with: .color(s.dim.opacity(0.55)))
    ctx.fill(laneDots, with: .color(s.mid))
    ctx.fill(laneBars, with: .color(s.ink))
    ctx.fill(laneSquares, with: .color(s.ink))
    if let liveMark {
        ctx.fill(Path(liveMark), with: .color(s.playhead ?? s.accent))
    }
    for (x, text) in numbers {
        ctx.draw(Text(text).font(s.numberFont).foregroundColor(s.labelInk),
                 at: CGPoint(x: x, y: laneY + lane / 2))
    }

    // Столбики: сетка от данных, как в обычной теме.
    let limit = waveH / 2 - 4
    let step = max(1.5, w.columnWidth)
    let binsPerColumn = max(1, Int((Double(step) * perPoint / Double(bin)).rounded()))
    let framesPerColumn = Double(binsPerColumn * bin)
    let colW = CGFloat(framesPerColumn / perPoint)
    let startFrame = (fromFrame / framesPerColumn).rounded(.down) * framesPerColumn
    // Точки имеют смысл от 5 px и шире; на мелких столбиках рисуем плашки.
    let pitch = max(5, colW)
    let dots = colW >= 5
    let radius = min(2.4, max(1.2, colW / 2.8))

    var played = Path(), ahead = Path()
    var frame = startFrame
    while true {
        let x = xOf(frame)
        if x > size.width + colW { break }
        defer { frame += framesPerColumn }
        guard x + colW >= 0 else { continue }
        var total: Float = 0
        if frame + framesPerColumn > 0 {
            let b0 = max(0, Int(max(0, frame)) / bin)
            let b1 = min(w.peaks.count, b0 + binsPerColumn)
            if b1 > b0 {
                for b in b0..<b1 { total = max(total, w.peaks[b]) }
            }
        }
        let half = max(2, CGFloat(total) * limit)
        let cx = x + colW / 2
        let isPlayed = cx < head
        if dots {
            var y = middle - half + pitch / 2
            while y < middle + half {
                let dot = CGRect(x: cx - radius, y: y - radius, width: radius * 2, height: radius * 2)
                if isPlayed { played.addEllipse(in: dot) } else { ahead.addEllipse(in: dot) }
                y += pitch
            }
        } else {
            let column = CGRect(x: x, y: middle - half, width: max(1, colW - 0.6), height: half * 2)
            if isPlayed { played.addRect(column) } else { ahead.addRect(column) }
        }
    }
    ctx.fill(played, with: .color(s.dim))
    ctx.fill(ahead, with: .color(s.ink))

    // Линии сетки — поверх волны и с просветом по краям: тонкая линия под
    // точками не читается, а просвет в цвет фона отделяет её от столбика.
    ctx.fill(quarters.strokedPath(StrokeStyle(lineWidth: 3)), with: .color(s.bg))
    ctx.fill(quarters, with: .color(s.grid))
    ctx.fill(bars.strokedPath(StrokeStyle(lineWidth: 3)), with: .color(s.bg))
    ctx.fill(bars, with: .color(s.mid))
    ctx.fill(squares.strokedPath(StrokeStyle(lineWidth: 3)), with: .color(s.bg))
    ctx.fill(squares, with: .color(s.ink))

    // Петля: скобки, как в макете, а не заливка.
    if w.loopIn >= 0 && w.loopOut > w.loopIn {
        let x0 = xOf(w.loopIn), x1 = xOf(w.loopOut)
        let color = w.loopOn ? s.loop : s.dim
        var brackets = Path()
        let arm: CGFloat = 10
        brackets.move(to: CGPoint(x: x0 + arm, y: waveTop + 2))
        brackets.addLine(to: CGPoint(x: x0, y: waveTop + 2))
        brackets.addLine(to: CGPoint(x: x0, y: laneY - 2))
        brackets.addLine(to: CGPoint(x: x0 + arm, y: laneY - 2))
        brackets.move(to: CGPoint(x: x1 - arm, y: waveTop + 2))
        brackets.addLine(to: CGPoint(x: x1, y: waveTop + 2))
        brackets.addLine(to: CGPoint(x: x1, y: laneY - 2))
        brackets.addLine(to: CGPoint(x: x1 - arm, y: laneY - 2))
        ctx.stroke(brackets, with: .color(color), lineWidth: 2)
        if x1 - x0 > 70, w.beatFrames > 1 {
            let beats = Int(((w.loopOut - w.loopIn) / w.beatFrames).rounded())
            ctx.draw(Text("LOOP \(beats)").font(s.numberFont).foregroundColor(color),
                     at: CGPoint(x: (x0 + x1) / 2, y: waveTop + 14))
        }
    }

    // Хот-кью: квадратики снизу с буквой, как в макете.
    let letters = Array("ABCDEFGH")
    var marks: [(Double, Color, String)] = []
    if w.cue >= 0 { marks.append((w.cue, s.cue, "CUE")) }
    for (i, frame) in w.hotCues.enumerated() {
        if let frame, i < s.cueColors.count, i < letters.count {
            marks.append((frame, s.cueColors[i], String(letters[i])))
        }
    }
    for (frame, color, label) in marks {
        let x = xOf(frame)
        guard x >= -20 && x <= size.width else { continue }
        ctx.fill(Path(CGRect(x: x, y: waveTop, width: 1, height: waveH)), with: .color(color))
        let box = CGRect(x: x, y: 0, width: label.count > 1 ? 32 : 17, height: top - 1)
        ctx.fill(Path(box), with: .color(color))
        ctx.draw(Text(label).font(s.numberFont).foregroundColor(s.labelInk),
                 at: CGPoint(x: box.midX, y: box.midY))
    }

    // Бегунок: линия и квадрат сверху.
    let headColor = s.playhead ?? s.accent
    ctx.fill(Path(CGRect(x: head - 1, y: 0, width: 2, height: size.height)), with: .color(headColor))
    ctx.fill(Path(CGRect(x: head - 5, y: 0, width: 10, height: 10)), with: .color(headColor))
}

/// Ручка из точек по макету Nothing: 25 точек на дуге в 270°, пройденные
/// крупные и в цвет текста, остальные мелкие и бледные; стрелка от центра
/// и красная ось. Живёт рядом с волной, чтобы её тоже можно было
/// отрисовать на Mac и посмотреть, не ставя приложение на iPad.
func drawDotKnob(_ ctx: inout GraphicsContext, size: CGSize, fraction: Double,
                 ink: Color, idle: Color, axis: Color) {
    let count = 25
    let c = CGPoint(x: size.width / 2, y: size.height / 2)
    let r = min(size.width, size.height) / 2 - 6
    let part = max(0, min(1, fraction))
    let passed = Int((Double(count - 1) * part).rounded())
    func point(_ degrees: Double, _ radius: CGFloat) -> CGPoint {
        let a = degrees * .pi / 180
        return CGPoint(x: c.x + cos(a) * radius, y: c.y - sin(a) * radius)
    }
    var on = Path(), off = Path()
    for i in 0..<count {
        let p = point(225 - 270 * Double(i) / Double(count - 1), r)
        let rad: CGFloat = i <= passed ? 2 : 1.4
        let dot = CGRect(x: p.x - rad, y: p.y - rad, width: rad * 2, height: rad * 2)
        if i <= passed { on.addEllipse(in: dot) } else { off.addEllipse(in: dot) }
    }
    ctx.fill(off, with: .color(idle))
    ctx.fill(on, with: .color(ink))
    var needle = Path()
    needle.move(to: c)
    needle.addLine(to: point(225 - 270 * part, r - 10))
    ctx.stroke(needle, with: .color(ink), lineWidth: 2)
    ctx.fill(Path(ellipseIn: CGRect(x: c.x - 3, y: c.y - 3, width: 6, height: 6)),
             with: .color(axis))
}

/// Статичная часть обзора: сам рисунок трека целиком.
func drawOverviewBars(_ ctx: inout GraphicsContext, size: CGSize, _ o: OverviewInput, _ s: WaveStyle) {
    guard !o.bars.isEmpty else {
        ctx.fill(Path(CGRect(x: 0, y: size.height / 2 - 1, width: size.width, height: 2)),
                 with: .color(s.dim))
        return
    }
    if s.dotted {
        // Макет показывает весь трек сегментами с просветом; высоту сегмента
        // оставляем по громкости, иначе пропадёт структура трека.
        let slot: CGFloat = 6
        let count = max(1, Int(size.width / slot))
        var segs = Path()
        let middle = size.height / 2
        for i in 0..<count {
            let from = i * o.bars.count / count
            let to = max(from + 1, (i + 1) * o.bars.count / count)
            var peak: Float = 0
            for b in from..<min(to, o.bars.count) { peak = max(peak, o.bars[b]) }
            let h = max(2, CGFloat(peak) * (middle - 1))
            segs.addRect(CGRect(x: CGFloat(i) * slot, y: middle - h,
                                width: slot - 1.5, height: h * 2))
        }
        ctx.fill(segs, with: .color(s.ink))
        return
    }
    let w = size.width / CGFloat(o.bars.count)
    let middle = size.height / 2
    let colored = o.low.count == o.bars.count && o.high.count == o.bars.count
    var full = Path(), low = Path()
    for (i, v) in o.bars.enumerated() {
        let h = max(1, CGFloat(v) * (middle - 2))
        let x = CGFloat(i) * w
        full.addRect(CGRect(x: x, y: middle - h, width: max(1, w - 0.4), height: h * 2))
        if colored {
            let hl = max(0.5, CGFloat(o.low[i]) * (middle - 2))
            low.addRect(CGRect(x: x, y: middle - hl, width: max(1, w - 0.4), height: hl * 2))
        }
    }
    ctx.fill(full, with: .color(colored ? s.high.opacity(0.85) : s.ink))
    if colored { ctx.fill(low, with: .color(s.low)) }
}

/// Подвижная часть обзора: затемнение сыгранного, петля, метки, бегунок.
func drawOverviewMarks(_ ctx: inout GraphicsContext, size: CGSize,
                       progress: Double, total: Double,
                       loopIn: Double, loopOut: Double,
                       cues: [Double?], _ s: WaveStyle) {
    let playedX = size.width * CGFloat(min(1, max(0, progress)))
    if loopIn >= 0 && loopOut > loopIn && total > 0 {
        let x0 = size.width * CGFloat(loopIn / total)
        let x1 = size.width * CGFloat(loopOut / total)
        ctx.fill(Path(CGRect(x: x0, y: 0, width: max(1, x1 - x0), height: size.height)),
                 with: .color(s.loop.opacity(0.3)))
    }
    if s.dotted {
        // В макете пройденное чёрное, а остаток бледный: гасим правую часть.
        ctx.fill(Path(CGRect(x: playedX, y: 0, width: size.width - playedX, height: size.height)),
                 with: .color(s.bg.opacity(0.62)))
    } else {
        ctx.fill(Path(CGRect(x: 0, y: 0, width: playedX, height: size.height)),
                 with: .color(s.bg.opacity(0.6)))
    }
    if total > 0 {
        for (i, frame) in cues.enumerated() {
            guard let frame, i < s.cueColors.count else { continue }
            let x = size.width * CGFloat(frame / total)
            ctx.fill(Path(CGRect(x: x - 1, y: 0, width: 2, height: 6)),
                     with: .color(s.cueColors[i]))
        }
    }
    ctx.fill(Path(CGRect(x: playedX - 1, y: 0, width: 2, height: size.height)),
             with: .color(s.accent))
}
