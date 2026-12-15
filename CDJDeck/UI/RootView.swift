import SwiftUI
import UniformTypeIdentifiers

/// Оболочка: строка навигации сверху и экран под ней. 1024×768, альбомная.
struct RootView: View {
    @EnvironmentObject var model: DeckModel
    @EnvironmentObject var settings: Settings
    @EnvironmentObject var net: NetworkLibrary
    @Environment(\.colorScheme) var scheme

    var body: some View {
        let theme = Theme.pick(dark: resolved == .dark)
        VStack(spacing: 16) {
            TopNav()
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
        .padding(20)
        .background(theme.bg.ignoresSafeArea())
        // Слои поверх экрана ставим ДО темы: иначе среда к ним не доходит,
        // и большой пад с экраном загрузки остаются светлыми в тёмной теме.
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
        .foregroundColor(theme.text)
        .environment(\.theme, theme)
        .preferredColorScheme(settings.colorScheme)
        .statusBar(hidden: true)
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

    private var resolved: ColorScheme {
        settings.colorScheme ?? scheme
    }
}

/// Верхняя строка по макету: марка слева, вкладки по центру с красной
/// точкой на текущей, связь и уровень справа.
struct TopNav: View {
    @EnvironmentObject var model: DeckModel
    @Environment(\.theme) var t

    var body: some View {
        HStack(spacing: 10) {
            HStack(alignment: .center, spacing: 8) {
                DotNumber(text: "CDJ·850", pitch: 3.4)
                Label11(text: "COMPANION")
            }
            .frame(width: 230, alignment: .leading)
            Spacer(minLength: 0)
            HStack(spacing: 2) {
                ForEach(Screen.allCases) { screen in
                    let here = model.screen == screen
                    Button { model.screen = screen } label: {
                        HStack(spacing: 8) {
                            if here {
                                Circle().fill(t.accent).frame(width: 6, height: 6)
                            }
                            Text(here ? "[ \(screen.title) ]" : screen.title)
                                .font(.ui(12, here ? .bold : .regular))
                                .tracking(t.tracking)
                                .foregroundColor(here ? t.strong : t.dim)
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
                LevelMeter(level: model.level, segments: 10).frame(width: 64, height: 8)
                StateDot(on: !model.devices.isEmpty)
                Label11(text: model.devices.isEmpty ? "нет пульта · deck 1" : "usb midi · deck 1",
                        color: t.text)
            }
            .frame(width: 230, alignment: .trailing)
        }
        .frame(height: 44)
        .overlay(alignment: .bottom) {
            Rectangle().fill(t.line).frame(height: 1).offset(y: 8)
        }
    }
}

/// Пока трек читается, экран говорит, чем занят. Без этого нажатие в
/// библиотеке выглядит так, будто приложение ничего не сделало.
struct LoadingVeil: View {
    @Environment(\.theme) var t
    let title: String
    let note: String

    var body: some View {
        ZStack {
            t.bg.opacity(0.9).ignoresSafeArea()
            VStack(spacing: 16) {
                TimelineView(.periodic(from: .now, by: 0.22)) { tick in
                    let step = Int(tick.date.timeIntervalSinceReferenceDate / 0.22) % 3
                    HStack(spacing: 10) {
                        ForEach(0..<3, id: \.self) { i in
                            Circle()
                                .fill(i == step ? t.accent : t.off)
                                .frame(width: 12, height: 12)
                        }
                    }
                }
                .frame(height: 12)
                Label11(text: note)
                Text(title.isEmpty ? "ТРЕК" : title)
                    .font(.ui(18, .medium)).foregroundColor(t.strong)
                    .lineLimit(2).multilineTextAlignment(.center)
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 26)
            .frame(maxWidth: 440)
            .panel()
        }
    }
}

/// Ошибки показываются полосой снизу и уходят по касанию.
struct ErrorBar: View {
    @EnvironmentObject var model: DeckModel
    @Environment(\.theme) var t

    var body: some View {
        if let error = model.error {
            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                Text(error).font(.ui(13, .medium)).lineLimit(2)
                Spacer(minLength: 0)
                Image(systemName: "xmark")
            }
            .foregroundColor(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: 620)
            .background(RoundedRectangle(cornerRadius: 14).fill(t.accent))
            .padding(.bottom, 10)
            .onTapGesture { model.error = nil }
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}
