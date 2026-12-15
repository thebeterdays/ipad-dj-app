import MediaPlayer
import SwiftUI

/// Музыка: слева источники, справа таблица треков, снизу строка действий.
/// Колонки и высоты строк — по макету: шапка 36, строка 50.
struct LibraryView: View {
    @EnvironmentObject var model: DeckModel
    @EnvironmentObject var library: MusicLibrary
    @EnvironmentObject var net: NetworkLibrary
    @Environment(\.theme) var t
    @State private var source = 0            // 0 iPad, 1 плейлисты, 2 папки, 3 недавние, 4 сеть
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

    private var sources: [(Int, String, Int)] {
        [(0, "музыка ipad", library.songs.count),
         (1, "плейлисты", library.playlists.count),
         (2, "папки", library.crates.count),
         (3, "недавние", library.recents.count),
         (4, "сеть", net.entries.count)]
    }

    var body: some View {
        VStack(spacing: 16) {
            PageHead(label: "музыка", title: "Музыка", note: "\(tracks.count) треков") {
                searchField
            }
            HStack(alignment: .top, spacing: 14) {
                sidebar.frame(width: 236)
                VStack(spacing: 0) {
                    switch source {
                    case 3: recents
                    case 4: network
                    default: table
                    }
                    footer
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .panel(14)
            }
        }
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

    // MARK: Поиск

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(.system(size: 12, weight: .bold))
                .foregroundColor(t.dim)
            TextField("поиск", text: $search)
                .font(.ui(13))
                .textFieldStyle(.plain)
                .autocorrectionDisabled()
            if !search.isEmpty {
                Button { search = "" } label: {
                    Image(systemName: "xmark").font(.system(size: 11, weight: .bold))
                        .foregroundColor(t.dim)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .frame(width: 260, height: 40)
        .overlay(Capsule().stroke(t.edge, lineWidth: 1))
    }

    // MARK: Источники

    private var sidebar: some View {
        VStack(spacing: 0) {
            Label11(text: "источники")
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: 24)
            ForEach(sources, id: \.0) { item in
                sourceRow(item.0, item.1, item.2)
            }
            if source == 1 && !library.playlists.isEmpty {
                Label11(text: "плейлисты")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: 28)
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(library.playlists.indices, id: \.self) { i in
                            subRow(library.playlists[i].name,
                                   count: library.playlists[i].tracks.count,
                                   on: playlist == i) { playlist = i }
                        }
                    }
                }
            }
            if source == 2 && !library.crates.isEmpty {
                Label11(text: "папки")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: 28)
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(library.crates) { crate in
                            subRow(crate.name, count: nil,
                                   on: library.openCrate?.id == crate.id) {
                                library.open(crate)
                            }
                            .contextMenu {
                                Button(role: .destructive) { library.removeCrate(crate) } label: {
                                    Text("Убрать папку")
                                }
                            }
                        }
                    }
                }
            }
            Spacer(minLength: 0)
            PillButton(title: "открыть файл") { model.pickingFile = true }
                .padding(.bottom, 6)
            PillButton(title: "добавить папку") { model.pickingFolder = true }
        }
        .frame(maxHeight: .infinity)
        .panel(14)
    }

    private func sourceRow(_ value: Int, _ name: String, _ count: Int) -> some View {
        Button { source = value } label: {
            HStack(spacing: 8) {
                Text(name.uppercased())
                    .font(.ui(12, source == value ? .bold : .regular))
                    .tracking(t.tracking * 0.6)
                    .foregroundColor(source == value ? t.strong : t.text)
                Spacer(minLength: 0)
                Text("\(count)").font(.ui(11)).foregroundColor(t.dim)
            }
            .padding(.horizontal, 10)
            .frame(height: 40)
            .background(RoundedRectangle(cornerRadius: 8)
                .fill(source == value ? t.inset : Color.clear))
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
    }

    private func subRow(_ name: String, count: Int?, on: Bool,
                        action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Circle().fill(on ? t.accent : t.off).frame(width: 5, height: 5)
                Text(name).font(.ui(12)).lineLimit(1)
                    .foregroundColor(on ? t.strong : t.text)
                Spacer(minLength: 0)
                if let count { Text("\(count)").font(.ui(10)).foregroundColor(t.dim) }
            }
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(RoundedRectangle(cornerRadius: 8).fill(on ? t.inset : Color.clear))
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
    }

    // MARK: Таблица

    private var tableHead: some View {
        HStack(spacing: 0) {
            Label11(text: "#").frame(width: 40, alignment: .leading)
            Label11(text: "название / исполнитель").frame(maxWidth: .infinity, alignment: .leading)
            Label11(text: "альбом").frame(width: 180, alignment: .leading)
            Label11(text: "время").frame(width: 72, alignment: .trailing)
            Label11(text: "состояние").frame(width: 104, alignment: .trailing)
        }
        .frame(height: 36)
        .rowDivider(false)
    }

    private var table: some View {
        VStack(spacing: 0) {
            tableHead
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        if source == 0 && library.access != .authorized { accessCard }
                        if library.scanning {
                            HStack(spacing: 10) {
                                ProgressView()
                                Text("Читаю медиатеку…").font(.ui(13)).foregroundColor(t.dim)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 24)
                        }
                        ForEach(Array(tracks.enumerated()), id: \.element.id) { index, track in
                            TrackRow(index: index + 1, track: track,
                                     selected: index == model.queueIndex) {
                                model.queueIndex = index
                                model.load(track: track)
                            }
                            .id(track.id)
                        }
                        if tracks.isEmpty && !library.scanning {
                            Text(emptyText).font(.ui(13)).foregroundColor(t.dim)
                                .frame(maxWidth: .infinity).padding(.vertical, 40)
                        }
                    }
                }
                .onChange(of: model.queueIndex) { index in
                    guard tracks.indices.contains(index) else { return }
                    withAnimation(.easeOut(duration: 0.15)) {
                        proxy.scrollTo(tracks[index].id, anchor: .center)
                    }
                }
            }
        }
        .frame(maxHeight: .infinity)
    }

    // MARK: Недавние

    private var recents: some View {
        VStack(spacing: 0) {
            Label11(text: "файлы, которые открывали")
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: 36)
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(library.recents.enumerated()), id: \.element.id) { index, file in
                        Button {
                            if let url = library.url(for: file) {
                                model.load(url: url, title: file.name)
                            } else {
                                model.error = "Файл «\(file.name)» больше недоступен"
                            }
                        } label: {
                            HStack(spacing: 12) {
                                Text("\(index + 1)").font(.ui(11)).foregroundColor(t.dim)
                                    .frame(width: 28, alignment: .leading)
                                Text(file.name).font(.ui(14)).lineLimit(1)
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 10, weight: .bold)).foregroundColor(t.dim)
                            }
                            .frame(height: 50)
                            .contentShape(Rectangle())
                            .rowDivider(index != 0)
                        }
                        .buttonStyle(.plain)
                    }
                    if library.recents.isEmpty {
                        Text("Пока ничего не открывали из «Файлов»")
                            .font(.ui(13)).foregroundColor(t.dim)
                            .frame(maxWidth: .infinity).padding(.vertical, 40)
                    }
                }
            }
        }
        .frame(maxHeight: .infinity)
    }

    // MARK: Сеть

    private var network: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "wifi").font(.system(size: 12, weight: .bold)).foregroundColor(t.dim)
                TextField("192.168.1.5:8080", text: $net.address)
                    .font(.ui(14))
                    .textFieldStyle(.plain)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .keyboardType(.URL)
                    .onSubmit { net.connect() }
                    .padding(.horizontal, 14)
                    .frame(height: 40)
                    .overlay(Capsule().stroke(t.edge, lineWidth: 1))
                PillButton(title: net.busy ? "…" : "подключиться", filled: true, height: 40) {
                    net.connect()
                }
                .frame(width: 160)
            }
            HStack(spacing: 10) {
                if !net.path.isEmpty {
                    Button { net.up() } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 11, weight: .bold))
                            .frame(width: 32, height: 32)
                            .foregroundColor(t.text)
                            .overlay(Circle().stroke(t.edge, lineWidth: 1))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                }
                Text(net.here).font(.ui(12)).foregroundColor(t.text)
                    .lineLimit(1).truncationMode(.head)
                Spacer(minLength: 0)
                Label11(text: net.status)
            }
            ScrollView {
                LazyVStack(spacing: 0) {
                    if let problem = net.problem {
                        HStack(alignment: .top, spacing: 10) {
                            Circle().fill(t.accent).frame(width: 6, height: 6).padding(.top, 6)
                            Text(problem).font(.ui(12)).foregroundColor(t.text)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 8).fill(t.inset))
                        .padding(.bottom, 8)
                    }
                    ForEach(Array(net.entries.enumerated()), id: \.element.id) { index, entry in
                        networkRow(entry, divider: index != 0)
                    }
                    if net.entries.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Как раздать музыку с Mac").font(.ui(14, .medium))
                            Text("В терминале на Mac: ./scripts/serve-music.sh ~/Music/dj\nОн напишет адрес — впишите его сюда. Трек скачивается на iPad и дальше играет уже без сети.\nВторой путь без скриптов: в «Файлах» подключите папку Mac по SMB и добавьте её во вкладке «ПАПКИ».")
                                .font(.ui(12)).foregroundColor(t.dim)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 8).fill(t.inset))
                        .padding(.top, 8)
                    }
                }
            }
        }
        .frame(maxHeight: .infinity)
    }

    private func networkRow(_ entry: NetworkLibrary.Entry, divider: Bool) -> some View {
        Button {
            if entry.isFolder {
                net.open(entry)
            } else {
                net.download(entry) { url, error in
                    if let url {
                        library.remember(url: url)
                        model.load(url: url,
                                   title: url.deletingPathExtension().lastPathComponent,
                                   scoped: false)
                    } else {
                        model.error = error ?? "Не удалось скачать"
                    }
                }
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: entry.isFolder ? "folder" : "arrow.down.circle")
                    .font(.system(size: 13))
                    .foregroundColor(entry.isFolder ? t.dim : t.strong)
                Text(entry.name).font(.ui(14)).lineLimit(1)
                Spacer(minLength: 0)
                if net.downloading == entry.name {
                    Label11(text: "качаю", color: t.accent)
                } else if !entry.isFolder && net.isCached(entry) {
                    Label11(text: "на ipad")
                }
            }
            .frame(height: 50)
            .contentShape(Rectangle())
            .rowDivider(divider)
        }
        .buttonStyle(.plain)
    }

    private var accessCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Нужен доступ к медиатеке").font(.ui(15, .medium))
            Text("Без доступа не видно музыку, которая уже лежит на iPad. Треки Apple Music по подписке всё равно не откроются: они закрыты DRM, звук из них прочитать нельзя.")
                .font(.ui(12)).foregroundColor(t.dim)
                .fixedSize(horizontal: false, vertical: true)
            PillButton(title: "разрешить", filled: true) { library.requestAccess() }
                .frame(width: 180)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(t.inset))
        .padding(.bottom, 10)
    }

    // MARK: Низ

    private var footer: some View {
        HStack(spacing: 10) {
            Label11(text: "в списке \(tracks.count)")
            if library.protectedCount > 0 && source < 2 {
                Label11(text: "под drm \(library.protectedCount)", color: t.accent)
            }
            Spacer(minLength: 0)
            if source == 0 && library.access == .authorized {
                PillButton(title: "обновить", height: 40) { library.reload() }
            }
            PillButton(title: "загрузить в деку", filled: true, height: 40) {
                guard tracks.indices.contains(model.queueIndex) else { return }
                model.load(track: tracks[model.queueIndex])
            }
            .frame(width: 200)
        }
        .frame(height: 56)
        .rowDivider()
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

/// Строка таблицы: номер, обложка, название и исполнитель, альбом, время.
struct TrackRow: View {
    @Environment(\.theme) var t
    let index: Int
    let track: LibraryTrack
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 0) {
                Group {
                    if selected {
                        Circle().fill(t.accent).frame(width: 6, height: 6)
                    } else {
                        Text("\(index)").font(.ui(11)).foregroundColor(t.dim)
                    }
                }
                .frame(width: 40, alignment: .leading)
                HStack(spacing: 10) {
                    Cover(track: track.playable ? track : nil, side: 34, radius: 4,
                          placeholder: track.playable ? "music.note" : "lock.fill")
                    VStack(alignment: .leading, spacing: 1) {
                        Text(track.title).font(.ui(14, selected ? .medium : .regular))
                            .foregroundColor(selected ? t.strong : t.text).lineLimit(1)
                        if !track.artist.isEmpty {
                            Text(track.artist).font(.ui(11)).foregroundColor(t.dim).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(track.album).font(.ui(12)).foregroundColor(t.dim).lineLimit(1)
                    .frame(width: 180, alignment: .leading)
                Text(track.duration > 0
                     ? String(format: "%d:%02d", Int(track.duration) / 60, Int(track.duration) % 60)
                     : "--:--")
                    .font(.ui(12)).foregroundColor(selected ? t.strong : t.dim)
                    .frame(width: 72, alignment: .trailing)
                Group {
                    if !track.playable {
                        Label11(text: "drm", color: t.accent)
                    } else if selected {
                        Label11(text: "в деке", color: t.strong)
                    } else {
                        Label11(text: "готов")
                    }
                }
                .frame(width: 104, alignment: .trailing)
            }
            .frame(height: 50)
            .background(selected ? t.inset : Color.clear)
            .contentShape(Rectangle())
            .rowDivider(index != 1)
            .opacity(track.playable ? 1 : 0.5)
        }
        .buttonStyle(.plain)
    }
}
