import SwiftUI

/// Большой пад поверх любого экрана: открывается кнопкой с плеера, работает
/// одним пальцем. Сверху XY-пад бит-эффекта, снизу фильтр во всю ширину —
/// на плеере он помещается только полоской, а крутить его хочется ладонью.
struct FXPadOverlay: View {
    @EnvironmentObject var model: DeckModel
    @Environment(\.theme) var t

    var body: some View {
        ZStack {
            Color.black.opacity(0.6)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture { model.fxPadOpen = false }

            VStack(spacing: 12) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Label11(text: "большой пад")
                        Text(model.fxKind.name.uppercased())
                            .font(.ui(22, .medium)).foregroundColor(t.strong)
                    }
                    Text(model.fxKind.hint).font(.ui(12)).foregroundColor(t.dim)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    Label11(text: model.bpm > 0
                            ? String(format: "%.1f BPM", model.bpm * model.core.tempo)
                            : "темп на слух")
                    Button { model.fxPadOpen = false } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .bold))
                            .frame(width: 44, height: 44)
                            .foregroundColor(t.text)
                            .overlay(Circle().stroke(t.edge, lineWidth: 1))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                }
                .frame(height: 48)

                HStack(spacing: 6) {
                    ForEach(FXKind.allCases) { kind in
                        PadButton(title: kind.name, on: model.fxKind == kind, height: 36) {
                            model.setFXKind(kind)
                        }
                    }
                }

                FXPad(beats: model.fxBeats, depth: model.fxDepth, on: model.fxOn,
                      steps: EffectsView.beatSteps,
                      labels: EffectsView.beatSteps.map(EffectsView.beatLabel),
                      changed: { beats, depth in
                          if beats != model.fxBeats { model.setFXBeats(beats) }
                          model.setFXDepth(depth)
                      },
                      pressed: { down in
                          if down { model.setFXOn(true) } else { model.releaseFX() }
                      })
                .frame(maxHeight: .infinity)

                HStack(alignment: .bottom, spacing: 14) {
                    FilterPad(kind: model.colorKind, value: model.filter,
                              active: abs(model.filter) > 0.03, latched: model.filterLatched,
                              changed: { model.setFilter($0) },
                              released: { model.releaseFilter() },
                              toggleLatch: { model.toggleFilterLatch() })
                    VStack(spacing: 8) {
                        HStack(spacing: 6) {
                            arrow("chevron.left") { model.cycleColorKind(-1) }
                            Label11(text: "цвет")
                            arrow("chevron.right") { model.cycleColorKind(1) }
                        }
                        PadButton(title: model.fxLatched ? "замок снять" : "замок эффекта",
                                  on: model.fxLatched, height: 42, tint: t.accent) {
                            model.toggleFXLatch()
                        }
                    }
                    .frame(width: 190)
                }
            }
            .frame(width: 860, height: 620)
            .panel(18)
        }
    }

    private func arrow(_ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .bold))
                .frame(width: 34, height: 34)
                .foregroundColor(t.text)
                .overlay(Circle().stroke(t.edge, lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
    }
}
