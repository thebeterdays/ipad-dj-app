import SwiftUI
import UniformTypeIdentifiers

/// Sidebar plus the screen it selects. 1024×768, iPad in landscape.
struct RootView: View {
    @EnvironmentObject var model: DeckModel
    @EnvironmentObject var settings: Settings
    @EnvironmentObject var net: NetworkLibrary
    @Environment(\.colorScheme) var scheme

    var body: some View {
        let theme = Theme.pick(style: settings.themeStyle, dark: resolved == .dark)
        Group {
            if theme.topNav {
                VStack(spacing: 14) {
                    TopNav()
                    screens
                }
            } else {
                HStack(spacing: 14) {
                    Sidebar()
                    screens
                }
            }
        }
        .padding(16)
        .foregroundColor(theme.text)
        .background(theme.bg.ignoresSafeArea())
        .environment(\.theme, theme)
        .preferredColorScheme(settings.colorScheme)
        .statusBar(hidden: true)
        .overlay(alignment: .bottom) { ErrorBar() }
        .overlay {
            if model.fxPadOpen { FXPadOverlay() }
        }
        .overlay {
            if model.loading || net.downloading != nil {
                LoadingVeil(title: net.downloading ?? model.loadingTitle,
                            note: net.downloading != nil ? "КАЧАЮ ПО СЕТИ" : model.loadingNote)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.18), value: model.loading)
        .animation(.easeInOut(duration: 0.18), value: net.downloading)
        .fileImporter(isPresented: $model.pickingFile,
                      allowedContentTypes: [.audio],
                      allowsMultipleSelection: false) { result in
            if case .success(let urls) = result, let url = urls.first {
                model.library.remember(url: url)
                model.load(url: url, title: url.deletingPathExtension().lastPathComponent)
            }
        }
        .background(
            Color.clear
                .fileImporter(isPresented: $model.pickingFolder,
                              allowedContentTypes: [.folder],
                              allowsMultipleSelection: false) { result in
                    if case .success(let urls) = result, let url = urls.first {
                        model.library.addCrate(url: url)
                        model.screen = .library
                    }
                }
        )
        .onAppear { model.start() }
    }

    private var screens: some View {
        ZStack {
            switch model.screen {
            case .player: PlayerView()
            case .library: LibraryView()
            case .effects: EffectsView()
            case .setup: SetupView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var resolved: ColorScheme {
        settings.colorScheme ?? scheme
    }
}

struct Sidebar: View {
    @EnvironmentObject var model: DeckModel
    @Environment(\.theme) var t

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "waveform")
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(t.ink)
                .frame(width: 48, height: 48)
                .card(radius: 14, fill: t.orange)
                .padding(.bottom, 6)
            ForEach(Screen.allCases) { screen in
                NavTile(icon: screen.icon, title: screen.title, on: model.screen == screen) {
                    model.screen = screen
                }
            }
            Spacer()
            LevelMeter(level: model.level, vertical: true)
                .frame(width: 10, height: 90)
            Circle()
                .fill(model.devices.isEmpty ? Color.gray : t.green)
                .frame(width: 10, height: 10)
                .overlay(Circle().stroke(t.line, lineWidth: 1.5))
            Text("CDJ-850").font(.ui(11))
            Text("DECK 1").font(.ui(11)).foregroundColor(t.dim)
        }
        .padding(.vertical, 12)
        .frame(width: 84)
        .frame(maxHeight: .infinity)
        .card()
    }
}

struct NavTile: View {
    @Environment(\.theme) var t
    let icon: String
    let title: String
    var on = false
    var enabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 19, weight: .semibold))
                Text(title).font(.ui(10)).tracking(0.4).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(width: 68, height: 62)
            .foregroundColor(on ? t.ink : t.text)
            .background(RoundedRectangle(cornerRadius: 14).fill(on ? t.orange : Color.clear))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(on ? t.line : Color.clear, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
    }
}



/// Верхняя строка по макету Nothing: марка слева, вкладки по центру с
/// красной точкой на текущей, состояние связи справа. Заменяет колонку
/// слева: в макете навигация идёт строкой, и экрану достаётся вся ширина.
struct TopNav: View {
    @EnvironmentObject var model: DeckModel
    @Environment(\.theme) var t

    var body: some View {
        HStack(spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("CDJ·850").font(t.digits(20))
                Text("COMPANION").font(.latin(11)).tracking(t.tracking)
                    .foregroundColor(t.dim)
            }
            .frame(width: 240, alignment: .leading)
            Spacer(minLength: 0)
            HStack(spacing: 2) {
                ForEach(Screen.allCases) { screen in
                    let here = model.screen == screen
                    Button { model.screen = screen } label: {
                        HStack(spacing: 8) {
                            if here {
                                Circle().fill(t.accentText).frame(width: 6, height: 6)
                            }
                            Text(here ? "[ \(screen.title) ]" : screen.title)
                                .font(.mono(12)).tracking(t.tracking)
                                .foregroundColor(here ? t.text : t.dim)
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                LevelMeter(level: model.level).frame(width: 64, height: 6)
                Circle()
                    .fill(model.devices.isEmpty ? t.dim.opacity(0.5) : t.green)
                    .frame(width: 8, height: 8)
                Text(model.devices.isEmpty ? "НЕТ ПУЛЬТА · DECK 1" : "USB MIDI · DECK 1")
                    .font(model.devices.isEmpty ? .mono(11) : .latin(11))
                    .tracking(t.tracking).lineLimit(1)
            }
            .frame(width: 240, alignment: .trailing)
        }
        .frame(height: 44)
    }
}

/// Пока трек читается, экран говорит, чем занят. Без этого нажатие в
/// библиотеке выглядит так, будто приложение ничего не сделало: файл с
/// диска или из сети открывается не мгновенно, а поиск темпа тем более.
struct LoadingVeil: View {
    @Environment(\.theme) var t
    let title: String
    let note: String

    var body: some View {
        ZStack {
            t.bg.opacity(0.82).ignoresSafeArea()
            VStack(spacing: 16) {
                TimelineView(.periodic(from: .now, by: 0.22)) { tick in
                    let step = Int(tick.date.timeIntervalSinceReferenceDate / 0.22) % 3
                    HStack(spacing: 10) {
                        ForEach(0..<3, id: \.self) { i in
                            Circle()
                                .fill(i == step ? t.accentText : t.line)
                                .frame(width: 12, height: 12)
                        }
                    }
                }
                .frame(height: 12)
                Text(note).font(.mono(12)).tracking(t.tracking).foregroundColor(t.dim)
                Text(title.isEmpty ? "ТРЕК" : title)
                    .font(.ui(18)).lineLimit(2).multilineTextAlignment(.center)
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 26)
            .frame(maxWidth: 440)
            .card()
        }
    }
}

/// Errors show up as a strip at the bottom and go away on tap.
struct ErrorBar: View {
    @EnvironmentObject var model: DeckModel
    @Environment(\.theme) var t

    var body: some View {
        if let error = model.error {
            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                Text(error).font(.ui(13, .semibold)).lineLimit(2)
                Spacer(minLength: 0)
                Image(systemName: "xmark")
            }
            .foregroundColor(t.alertInk)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: 620)
            .card(radius: 14, fill: t.yellow)
            .padding(.bottom, 10)
            .onTapGesture { model.error = nil }
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}
