import SwiftUI

/// Большой пад поверх любого экрана: открывается кнопкой с плеера, работает
/// одним пальцем. Палец лёг — эффект пошёл, ведёшь — меняются длина и
/// глубина, снял — отпустило. Замки оставляют включённым.
struct FXPadOverlay: View {
    @EnvironmentObject var model: DeckModel
    @Environment(\.theme) var t

    var body: some View {
        ZStack {
            Color.black.opacity(0.55)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture { model.fxPadOpen = false }

            VStack(spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(model.fxKind.name).font(.ui(24))
                    Text(model.fxKind.hint).font(.ui(12, .medium)).foregroundColor(t.dim)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    Text(model.bpm > 0
                         ? String(format: "%.1f BPM", model.bpm * model.core.tempo)
                         : "темп на слух")
                        .font(.mono(12)).foregroundColor(t.dim)
                    Button { model.fxPadOpen = false } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .bold))
                            .frame(width: 40, height: 36)
                            .foregroundColor(t.text)
                            .card(radius: 10, fill: t.inset)
                    }
                    .buttonStyle(.plain)
                }
                .frame(height: 36)

                HStack(spacing: 5) {
                    ForEach(FXKind.allCases) { kind in
                        PadButton(title: kind.name, on: model.fxKind == kind,
                                  onColor: Theme.orange, height: 38) {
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

                HStack(spacing: 6) {
                    TouchStrip(title: model.colorKind.name, value: model.filter, range: -1...1,
                               bipolar: true, active: abs(model.filter) > 0.03,
                               color: Theme.pink, height: 52,
                               caption: abs(model.filter) < 0.03 ? "центр"
                                : String(format: "%+.0f", model.filter * 100)) {
                        model.setFilter($0)
                    } released: {
                        model.releaseFilter()
                    }
                    LockButton(on: model.filterLatched, color: Theme.pink, height: 52) {
                        model.toggleFilterLatch()
                    }
                    PadButton(title: model.fxLatched ? "ЗАМОК СНЯТЬ" : "ЗАМОК ЭФФЕКТА",
                              on: model.fxLatched, onColor: Theme.red, height: 52) {
                        model.toggleFXLatch()
                    }
                    .frame(width: 170)
                }
                .frame(height: 52)
            }
            .padding(14)
            .frame(width: 820, height: 580)
            .card()
        }
    }
}
