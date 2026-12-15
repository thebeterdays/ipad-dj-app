import SwiftUI
import UniformTypeIdentifiers

/// Sidebar plus the screen it selects. 1024×768, iPad in landscape.
struct RootView: View {
    @EnvironmentObject var model: DeckModel
    @EnvironmentObject var settings: Settings
    @Environment(\.colorScheme) var scheme

    var body: some View {
        let theme = Theme.pick(style: settings.themeStyle, dark: resolved == .dark)
        HStack(spacing: 14) {
            Sidebar()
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
