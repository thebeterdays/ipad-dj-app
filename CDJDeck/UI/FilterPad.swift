import SwiftUI
import UIKit

/// Фильтр под ладонь, а не полоска в углу. Палец лёг — фильтр пошёл,
/// ведёшь влево срезается верх, вправо низ; снял — вернулось в центр,
/// если не стоит замок. Центр ловится «ступенькой»: рядом с серединой
/// значение прилипает к нулю, иначе ровно отпустить фильтр пальцем
/// почти невозможно.
struct FilterPad: View {
    @Environment(\.theme) var t
    let kind: ColorFX
    let value: Double
    let active: Bool
    let latched: Bool
    var compact = false
    let changed: (Double) -> Void
    let released: () -> Void
    let toggleLatch: () -> Void
    /// Нажатие на имя переключает цвет звука: на плеере нет места под ряд стрелок.
    var cycleKind: (() -> Void)? = nil

    @State private var pressed = false
    @State private var side = 0              // -1 слева, 0 центр, 1 справа
    private let tick = UIImpactFeedbackGenerator(style: .rigid)

    private var text: String {
        if abs(value) < 0.03 { return "0" }
        return String(format: "%+.0f", value * 100)
    }

    /// Что делают половины хода у текущего цветного эффекта.
    private var halves: (String, String) {
        switch kind {
        case .filter: return ("срез верха · lp", "срез низа · hp")
        case .sweep: return ("полоса вниз", "полоса вверх")
        case .crush: return ("грубее частота", "грубее биты")
        case .dubEcho: return ("короче хвост", "длиннее хвост")
        case .noise: return ("низкий шум", "высокий шум")
        case .space: return ("ближе", "дальше в зал")
        }
    }

    var body: some View {
        if compact {
            // На плеере места мало: имя и значение уезжают внутрь поля,
            // а замок встаёт рядом. Сам ход остаётся таким же широким.
            HStack(spacing: 8) {
                field
                    .overlay(alignment: .leading) {
                        Button { cycleKind?() } label: {
                            HStack(spacing: 5) {
                                Label11(text: kind.name, color: active ? t.strong : t.dim)
                                Image(systemName: "arrow.triangle.2.circlepath")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundColor(t.dim)
                            }
                            .padding(.horizontal, 10)
                            .frame(height: 30)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(cycleKind == nil)
                        .padding(.leading, 4)
                    }
                    .overlay(alignment: .trailing) {
                        DotNumber(text: text, pitch: 2.6,
                                  color: active ? t.accent : t.strong)
                            .padding(.trailing, 12)
                            .allowsHitTesting(false)
                    }
                lockButton
            }
        } else {
            VStack(spacing: 8) {
                HStack(spacing: 10) {
                    Label11(text: kind.name, color: active ? t.strong : t.dim)
                    Spacer(minLength: 0)
                    DotNumber(text: text, pitch: 3.0,
                              color: active ? t.accent : t.strong)
                    lockButton
                }
                field
                HStack(spacing: 8) {
                    Label11(text: halves.0)
                    Spacer(minLength: 0)
                    Label11(text: "центр")
                    Spacer(minLength: 0)
                    Label11(text: halves.1)
                }
            }
        }
    }

    private var lockButton: some View {
        Button(action: toggleLatch) {
            Image(systemName: latched ? "lock.fill" : "lock.open")
                .font(.system(size: 12, weight: .bold))
                .frame(width: 42, height: compact ? 54 : 34)
                .foregroundColor(latched ? t.onFill : t.dim)
                .background(Capsule().fill(latched ? t.strong : .clear))
                .overlay(Capsule().stroke(latched ? .clear : t.edge, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private var field: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let f = CGFloat((min(max(value, -1), 1) + 1) / 2)
            let x = f * w
            Canvas { ctx, size in
                let mid = size.width / 2
                ctx.fill(Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 8),
                         with: .color(t.inset))
                // Точечная сетка: по ней видно, насколько увёл фильтр.
                var dots = Path()
                let cols = 25, rows = max(2, Int(size.height / 16))
                for c in 0..<cols {
                    for r in 0..<rows {
                        let dx = size.width * (CGFloat(c) + 0.5) / CGFloat(cols)
                        let dy = size.height * (CGFloat(r) + 0.5) / CGFloat(rows)
                        dots.addEllipse(in: CGRect(x: dx - 1.4, y: dy - 1.4, width: 2.8, height: 2.8))
                    }
                }
                ctx.fill(dots, with: .color(t.dim.opacity(0.5)))
                // Ход от середины: сразу видно сторону и глубину.
                let from = min(mid, x), to = max(mid, x)
                ctx.fill(Path(CGRect(x: from, y: 0, width: to - from, height: size.height)),
                         with: .color((active ? t.accent : t.strong).opacity(0.14)))
                // Середина.
                ctx.fill(Path(CGRect(x: mid - 0.5, y: 0, width: 1, height: size.height)),
                         with: .color(t.dim))
                // Ручка.
                let hw: CGFloat = pressed ? 8 : 6
                let handle = CGRect(x: min(max(x - hw / 2, 0), size.width - hw), y: 0,
                                    width: hw, height: size.height)
                ctx.fill(Path(roundedRect: handle, cornerRadius: hw / 2),
                         with: .color(active ? t.accent : t.strong))
            }
            .frame(width: w, height: h)
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(t.edge, lineWidth: 1))
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { move in
                        if !pressed { pressed = true; tick.prepare() }
                        var p = Double(move.location.x / max(1, w)) * 2 - 1
                        p = min(max(p, -1), 1)
                        if abs(p) < 0.06 { p = 0 }      // площадка в центре
                        let now = p > 0.06 ? 1 : (p < -0.06 ? -1 : 0)
                        if now != side {
                            side = now
                            tick.impactOccurred(intensity: now == 0 ? 0.9 : 0.5)
                        }
                        changed(p)
                    }
                    .onEnded { _ in
                        pressed = false
                        side = 0
                        released()
                    }
            )
            .onTapGesture(count: 2) { changed(0); released() }
        }
        .frame(height: compact ? 54 : 76)
    }
}
