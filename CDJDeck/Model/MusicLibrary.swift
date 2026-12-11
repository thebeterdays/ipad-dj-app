import Foundation
import MediaPlayer
import UniformTypeIdentifiers

/// One line in the library list.
struct LibraryTrack: Identifiable, Hashable {
    let id: String
    let title: String
    let artist: String
    let album: String
    let duration: Double
    /// nil when the file cannot be read: Apple Music by subscription keeps
    /// its tracks under DRM and gives no URL at all.
    let url: URL?
    /// Files from the picker need their security scope opened first.
    var scoped = false
    /// Медиатека отдаёт обложку объектом, файлы — тегами внутри себя.
    var artwork: MPMediaItemArtwork?

    var playable: Bool { url != nil }
}

/// A folder the user let us into: a crate of tracks.
struct Crate: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var bookmark: Data
}

/// Single files opened through the picker.
struct RecentFile: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var bookmark: Data
}

/// The iPad's own music plus the folders and files the user pointed us at.
final class MusicLibrary: ObservableObject {
    @Published var access = MPMediaLibrary.authorizationStatus()
    @Published var songs: [LibraryTrack] = []
    @Published var playlists: [(name: String, tracks: [LibraryTrack])] = []
    @Published var scanning = false
    @Published var crates: [Crate] = []
    @Published var recents: [RecentFile] = []
    @Published var crateTracks: [LibraryTrack] = []
    @Published var openCrate: Crate?
    /// Папка, доступ к которой мы держим открытым, пока крейт открыт.
    private var heldFolder: URL?
    @Published var note: String?

    /// How many tracks in the media library are locked by DRM.
    @Published var protectedCount = 0

    private let store = UserDefaults.standard

    init() {
        crates = decode([Crate].self, "crates") ?? []
        recents = decode([RecentFile].self, "recents") ?? []
    }

    // MARK: Media library

    func requestAccess() {
        MPMediaLibrary.requestAuthorization { [weak self] status in
            DispatchQueue.main.async {
                self?.access = status
                if status == .authorized { self?.reload() }
            }
        }
    }

    func reload() {
        guard access == .authorized else { return }
        scanning = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let query = MPMediaQuery.songs()
            query.groupingType = .title
            var found: [LibraryTrack] = []
            var locked = 0
            for item in query.items ?? [] {
                guard item.mediaType == .music else { continue }
                if item.assetURL == nil { locked += 1 }
                found.append(Self.convert(item))
            }
            found.sort { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }

            var lists: [(String, [LibraryTrack])] = []
            if let collections = MPMediaQuery.playlists().collections {
                for collection in collections {
                    let name = (collection as? MPMediaPlaylist)?.name ?? "Плейлист"
                    let tracks = collection.items.compactMap { $0.mediaType == .music ? Self.convert($0) : nil }
                    if !tracks.isEmpty { lists.append((name, tracks)) }
                }
            }

            DispatchQueue.main.async {
                self?.songs = found
                self?.playlists = lists.map { (name: $0.0, tracks: $0.1) }
                self?.protectedCount = locked
                self?.scanning = false
            }
        }
    }

    private static func convert(_ item: MPMediaItem) -> LibraryTrack {
        LibraryTrack(id: String(item.persistentID),
                     title: item.title ?? "Без названия",
                     artist: item.artist ?? "",
                     album: item.albumTitle ?? "",
                     duration: item.playbackDuration,
                     url: item.assetURL,
                     artwork: item.artwork)
    }

    // MARK: Folders and files

    func addCrate(url: URL) {
        guard let data = bookmark(for: url) else { return }
        let crate = Crate(name: url.lastPathComponent, bookmark: data)
        crates.removeAll { $0.name == crate.name }
        crates.insert(crate, at: 0)
        encode(crates, "crates")
        open(crate)
    }

    func removeCrate(_ crate: Crate) {
        crates.removeAll { $0.id == crate.id }
        encode(crates, "crates")
        if openCrate?.id == crate.id { openCrate = nil; crateTracks = [] }
    }

    func remember(url: URL) {
        guard let data = bookmark(for: url) else { return }
        let file = RecentFile(name: url.lastPathComponent, bookmark: data)
        recents.removeAll { $0.name == file.name }
        recents.insert(file, at: 0)
        if recents.count > 40 { recents.removeLast(recents.count - 40) }
        encode(recents, "recents")
    }

    func clearRecents() {
        recents = []
        encode(recents, "recents")
    }

    /// Показывает музыку крейта. Доступ к папке остаётся открытым, пока крейт
    /// открыт: трек грузится позже, уже после выхода отсюда, и без доступа
    /// чтение падает с ошибкой. Закрываем при переходе к другому крейту.
    func open(_ crate: Crate) {
        releaseFolder()
        openCrate = crate
        crateTracks = []
        note = nil
        guard let folder = resolve(crate.bookmark) else {
            note = "Папка «\(crate.name)» больше недоступна"
            return
        }
        if folder.startAccessingSecurityScopedResource() { heldFolder = folder }
        let keys: [URLResourceKey] = [.isDirectoryKey, .fileSizeKey]
        guard let walker = FileManager.default.enumerator(at: folder,
                                                          includingPropertiesForKeys: keys,
                                                          options: [.skipsHiddenFiles]) else { return }
        var found: [LibraryTrack] = []
        for case let file as URL in walker {
            guard Self.isAudio(file) else { continue }
            found.append(LibraryTrack(id: file.path,
                                      title: file.deletingPathExtension().lastPathComponent,
                                      artist: file.pathExtension.uppercased(),
                                      album: crate.name,
                                      duration: 0,
                                      url: file,
                                      scoped: true))
            if found.count > 3000 { break }
        }
        found.sort { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        crateTracks = found
        if found.isEmpty { note = "В папке «\(crate.name)» не нашлось музыки" }
    }

    func url(for recent: RecentFile) -> URL? { resolve(recent.bookmark) }

    /// Отпускает доступ к папке открытого крейта.
    func releaseFolder() {
        if let folder = heldFolder {
            folder.stopAccessingSecurityScopedResource()
            heldFolder = nil
        }
    }

    static func isAudio(_ url: URL) -> Bool {
        guard let type = UTType(filenameExtension: url.pathExtension.lowercased()) else {
            return ["mp3", "m4a", "wav", "aif", "aiff", "flac", "caf", "aac"]
                .contains(url.pathExtension.lowercased())
        }
        return type.conforms(to: .audio)
    }

    // MARK: Bookmarks

    private func bookmark(for url: URL) -> Data? {
        let opened = url.startAccessingSecurityScopedResource()
        defer { if opened { url.stopAccessingSecurityScopedResource() } }
        return try? url.bookmarkData()
    }

    private func resolve(_ data: Data) -> URL? {
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: [], relativeTo: nil,
                                 bookmarkDataIsStale: &stale) else { return nil }
        return url
    }

    private func encode<T: Encodable>(_ value: T, _ key: String) {
        store.set(try? JSONEncoder().encode(value), forKey: key)
    }

    private func decode<T: Decodable>(_ type: T.Type, _ key: String) -> T? {
        guard let data = store.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
