import MediaPlayer
import SwiftUI

/// Music screen: the iPad's own library, folders the user let us into, and
/// single files from the Files app.
struct LibraryView: View {
    @EnvironmentObject var model: DeckModel
    @EnvironmentObject var library: MusicLibrary
    @Environment(\.theme) var t
    @State private var source = 0            // 0 iPad, 1 playlists, 2 folders, 3 recent
    @State private var search = ""
    @State private var playlist = 0

    private var tracks: [LibraryTrack] {
        let base: [LibraryTrack]
        switch source {
        case 1:
            base = library.playlists.indices.contains(playlist) ? library.playlists[playlist].tracks : []
        case 2:
            base = library.crateTracks
        case 3:
            base = []
        default:
            base = library.songs
        }
        guard !search.isEmpty else { return base }
        return base.filter {
            $0.title.localizedCaseInsensitiveContains(search)
                || $0.artist.localizedCaseInsensitiveContains(search)
                || $0.album.localizedCaseInsensitiveContains(search)
        }
    }

    var body: some View {
        VStack(spacing: 10) {
            header
            if source == 3 {
                recents
            } else {
                list
            }
            footer
        }
        .panel()
        .onAppear {
            if library.access == .authorized && library.songs.isEmpty { library.reload() }
            model.setQueue(tracks)
        }
        .onChange(of: source) { _ in model.setQueue(tracks) }
        .onChange(of: playlist) { _ in model.setQueue(tracks) }
        .onChange(of: search) { _ in model.setQueue(tracks) }
        .onChange(of: library.songs.count) { _ in model.setQueue(tracks) }
        .onChange(of: library.crateTracks.count) { _ in model.setQueue(tracks) }
    }

    // MARK: Pieces

    private var header: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                SegmentRow(options: [(0, "МУЗЫКА iPad"), (1, "ПЛЕЙЛИСТЫ"), (2, "ПАПКИ"), (3, "НЕДАВНИЕ")],
                           selected: source, height: 36) { source = $0 }
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").font(.system(size: 13, weight: .bold))
                        .foregroundColor(t.dim)
                    TextField("поиск", text: $search)
                        .font(.ui(14, .medium))
                        .textFieldStyle(.plain)
                        .autocorrectionDisabled()
                    if !search.isEmpty {
                        Button { search = "" } label: {
                            Image(systemName: "xmark.circle.fill").foregroundColor(t.dim)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .frame(width: 240, height: 36)
                .card(radius: 12, fill: t.inset)
            }
            if source == 1 && !library.playlists.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(library.playlists.indices, id: \.self) { i in
                            Button { playlist = i } label: {
                                Text(library.playlists[i].name)
                                    .font(.ui(12))
                                    .lineLimit(1)
                                    .padding(.horizontal, 12)
                                    .frame(height: 30)
                                    .foregroundColor(playlist == i ? Theme.ink : t.text)
                                    .card(radius: 9, fill: playlist == i ? Theme.cyan : t.inset)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(height: 32)
            }
            if source == 2 && !library.crates.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(library.crates) { crate in
                            Button { library.open(crate) } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "folder.fill").font(.system(size: 11))
                                    Text(crate.name).font(.ui(12)).lineLimit(1)
                                }
                                .padding(.horizontal, 12)
                                .frame(height: 30)
                                .foregroundColor(library.openCrate?.id == crate.id ? Theme.ink : t.text)
                                .card(radius: 9, fill: library.openCrate?.id == crate.id ? Theme.lime : t.inset)
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button(role: .destructive) { library.removeCrate(crate) } label: {
                                    Text("Убрать папку")
                                }
                            }
                        }
                    }
                }
                .frame(height: 32)
            }
        }
    }

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 4) {
                    if source == 0 && library.access != .authorized {
                        accessCard
                    }
                    if library.scanning {
                        HStack { ProgressView(); Text("Читаю медиатеку…").font(.ui(13)) }
                            .padding(.vertical, 20)
                    }
                    ForEach(Array(tracks.enumerated()), id: \.element.id) { index, track in
                        TrackRow(track: track, selected: index == model.queueIndex) {
                            model.queueIndex = index
                            model.load(track: track)
                        }
                        .id(track.id)
                    }
                    if tracks.isEmpty && !library.scanning {
                        Text(emptyText).font(.ui(13, .medium)).foregroundColor(t.dim)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 30)
                    }
                }
                .padding(.vertical, 2)
            }
            .onChange(of: model.queueIndex) { index in
                guard tracks.indices.contains(index) else { return }
                withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo(tracks[index].id, anchor: .center) }
            }
        }
    }

    private var recents: some View {
        ScrollView {
            LazyVStack(spacing: 4) {
                ForEach(library.recents) { file in
                    Button {
                        if let url = library.url(for: file) {
                            model.load(url: url, title: file.name)
                        } else {
                            model.error = "Файл «\(file.name)» больше недоступен"
                        }
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "doc").font(.system(size: 14))
                            Text(file.name).font(.ui(14)).lineLimit(1)
                            Spacer()
                        }
                        .padding(.horizontal, 12)
                        .frame(height: 44)
                        .card(radius: 11, fill: t.inset)
                    }
                    .buttonStyle(.plain)
                }
                if library.recents.isEmpty {
                    Text("Пока ничего не открывали из «Файлов»")
                        .font(.ui(13, .medium)).foregroundColor(t.dim)
                        .frame(maxWidth: .infinity).padding(.vertical, 30)
                }
            }
        }
    }

    private var accessCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Нужен доступ к медиатеке").font(.ui(15))
            Text("Без доступа не видно музыку, которая уже лежит на iPad. Треки Apple Music по подписке всё равно не откроются: они закрыты DRM, звук из них прочитать нельзя.")
                .font(.ui(12, .medium)).foregroundColor(t.dim)
                .fixedSize(horizontal: false, vertical: true)
            PadButton(title: "РАЗРЕШИТЬ", onColor: Theme.lime, height: 40) { library.requestAccess() }
        }
        .padding(12)
        .card(radius: 14, fill: t.inset)
        .padding(.bottom, 6)
    }

    private var footer: some View {
        HStack(spacing: 8) {
            PadButton(title: "ОТКРЫТЬ ФАЙЛ", height: 40) { model.pickingFile = true }
            PadButton(title: "ДОБАВИТЬ ПАПКУ", height: 40) { model.pickingFolder = true }
            if source == 0 && library.access == .authorized {
                PadButton(title: "ОБНОВИТЬ", height: 40) { library.reload() }
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 1) {
                Text("\(tracks.count) треков").font(.mono(12)).foregroundColor(t.dim)
                if library.protectedCount > 0 && source < 2 {
                    Text("\(library.protectedCount) под DRM").font(.mono(11)).foregroundColor(Theme.red)
                }
            }
        }
    }

    private var emptyText: String {
        switch source {
        case 1: return "Плейлистов на iPad не нашлось"
        case 2: return library.crates.isEmpty
            ? "Добавьте папку с музыкой: она останется доступной и после перезапуска"
            : (library.note ?? "В этой папке музыки нет")
        default: return library.access == .authorized
            ? "В медиатеке iPad музыки не нашлось"
            : "Разрешите доступ или откройте файл из «Файлов»"
        }
    }
}

struct TrackRow: View {
    @Environment(\.theme) var t
    let track: LibraryTrack
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: track.playable ? "music.note" : "lock.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(track.playable ? (selected ? Theme.ink : t.dim) : Theme.red)
                    .frame(width: 18)
                VStack(alignment: .leading, spacing: 1) {
                    Text(track.title).font(.ui(14)).lineLimit(1)
                    if !track.artist.isEmpty || !track.album.isEmpty {
                        Text([track.artist, track.album].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.ui(11, .medium))
                            .foregroundColor(selected ? Theme.ink.opacity(0.7) : t.dim)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                if !track.playable {
                    Text("DRM").font(.mono(10)).foregroundColor(Theme.red)
                }
                if track.duration > 0 {
                    Text(String(format: "%d:%02d", Int(track.duration) / 60, Int(track.duration) % 60))
                        .font(.mono(12))
                        .foregroundColor(selected ? Theme.ink.opacity(0.8) : t.dim)
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 44)
            .foregroundColor(selected ? Theme.ink : t.text)
            .card(radius: 11, fill: selected ? Theme.cyan : t.inset)
            .opacity(track.playable ? 1 : 0.55)
        }
        .buttonStyle(.plain)
    }
}
