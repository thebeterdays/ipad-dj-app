import Foundation

/// Музыка с компьютера по Wi-Fi.
///
/// На Mac запускается обычная раздача папки (`scripts/serve-music.sh`, внутри
/// `python3 -m http.server`), iPad её листает и копирует треки к себе.
/// Именно копирует, а не играет по сети: трек всё равно читается в память
/// целиком, а копия доиграет, даже если Wi-Fi пропадёт посреди сета.
/// Второй путь, без всякого кода, — подключить папку Mac по SMB прямо в
/// «Файлах» и добавить её во вкладке «Папки»; про это написано в README.
final class NetworkLibrary: ObservableObject {
    struct Entry: Identifiable, Hashable {
        let name: String
        let isFolder: Bool
        var id: String { name }
    }

    @Published var address: String { didSet { store.set(address, forKey: "netAddress") } }
    @Published var path: [String] = []
    @Published var entries: [Entry] = []
    @Published var status = ""
    /// Что именно не вышло — отдельно от короткой строки состояния,
    /// потому что в строку такой текст не влезает.
    @Published var problem: String?
    @Published var busy = false
    @Published var downloading: String?

    private let store = UserDefaults.standard

    init() {
        address = store.string(forKey: "netAddress") ?? ""
    }

    // MARK: Адреса

    /// Корень раздачи. Без схемы считаем http, без порта — 8080.
    private var root: URL? {
        var text = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if !text.contains("://") { text = "http://" + text }
        guard var parts = URLComponents(string: text), parts.host?.isEmpty == false else { return nil }
        if parts.port == nil { parts.port = 8080 }
        parts.path = parts.path.hasSuffix("/") || parts.path.isEmpty ? parts.path : parts.path + "/"
        return parts.url
    }

    private var current: URL? {
        guard var url = root else { return nil }
        for part in path { url.appendPathComponent(part, isDirectory: true) }
        return url
    }

    func url(for entry: Entry) -> URL? {
        current?.appendingPathComponent(entry.name, isDirectory: entry.isFolder)
    }

    /// Куда кладём скачанное.
    static var downloads: URL {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Сеть", isDirectory: true)
    }

    func localURL(name: String) -> URL {
        Self.downloads.appendingPathComponent(name)
    }

    func isCached(_ entry: Entry) -> Bool {
        FileManager.default.fileExists(atPath: localURL(name: entry.name).path)
    }

    var here: String { path.isEmpty ? "/" : "/" + path.joined(separator: "/") }

    // MARK: Листание

    func connect() {
        path = []
        reload()
    }

    func open(_ entry: Entry) {
        guard entry.isFolder else { return }
        path.append(entry.name)
        reload()
    }

    func up() {
        guard !path.isEmpty else { return }
        path.removeLast()
        reload()
    }

    func reload() {
        guard let url = current else {
            status = "Нет адреса"
            problem = "Впишите адрес, который написал скрипт на компьютере, например 192.168.1.5:8080"
            entries = []
            return
        }
        busy = true
        status = "Читаю \(url.host ?? "")\(here)…"
        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        request.cachePolicy = .reloadIgnoringLocalCacheData
        URLSession.shared.dataTask(with: request) { [weak self] data, response, error in
            DispatchQueue.main.async {
                guard let self else { return }
                self.busy = false
                if let error {
                    self.entries = []
                    self.status = "Нет связи"
                    self.problem = Self.explain(error)
                    return
                }
                let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                guard code == 200, let data, let text = String(data: data, encoding: .utf8) else {
                    self.entries = []
                    self.status = "Ответ \(code)"
                    self.problem = code == 404
                        ? "На ПК нет такой папки: сервер раздаёт другую."
                        : "Сервер ответил \(code) вместо списка файлов."
                    return
                }
                self.problem = nil
                let all = Self.links(in: text)
                self.entries = all.filter { $0.isFolder || MusicLibrary.isAudio(URL(fileURLWithPath: $0.name)) }
                let songs = self.entries.filter { !$0.isFolder }.count
                let folders = self.entries.count - songs
                self.status = self.entries.isEmpty
                    ? "Пусто: ни папок, ни музыки"
                    : "Папок: \(folders) · треков: \(songs)"
            }
        }.resume()
    }

    /// Человеческое объяснение вместо «The request timed out».
    static func explain(_ error: Error) -> String {
        switch (error as? URLError)?.code {
        case .some(.timedOut):
            return "Компьютер не ответил. Чаще всего это брандмауэр Windows: "
                 + "запустите на ПК allow-firewall.bat и попробуйте снова. "
                 + "Ещё проверьте, что адрес тот самый, что написал скрипт."
        case .some(.cannotConnectToHost):
            return "Адрес есть, но порт закрыт: сервер на компьютере не запущен "
                 + "или слушает другой порт."
        case .some(.cannotFindHost), .some(.dnsLookupFailed):
            return "Такого адреса в сети нет — проверьте цифры."
        case .some(.notConnectedToInternet), .some(.networkConnectionLost):
            return "iPad не в сети. Нужен тот же Wi-Fi, что у компьютера."
        case .some(.appTransportSecurityRequiresSecureConnection):
            return "iOS не пустила обычный http. Так бывает, если адрес не из локальной сети."
        default:
            return error.localizedDescription
        }
    }

    /// Ссылки из обычного листинга каталога; хватает и python, и nginx.
    static func links(in html: String) -> [Entry] {
        guard let re = try? NSRegularExpression(pattern: "href\\s*=\\s*\"([^\"]+)\"",
                                                options: [.caseInsensitive]) else { return [] }
        let ns = html as NSString
        var out: [Entry] = []
        var seen = Set<String>()
        for match in re.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
            var href = ns.substring(with: match.range(at: 1))
            guard !href.isEmpty, !href.hasPrefix("?"), !href.hasPrefix("#"),
                  !href.hasPrefix("/"), !href.contains("://"), href != "../" else { continue }
            let isFolder = href.hasSuffix("/")
            if isFolder { href.removeLast() }
            guard let name = href.removingPercentEncoding,
                  !name.isEmpty, name != "..", !seen.contains(name) else { continue }
            seen.insert(name)
            out.append(Entry(name: name, isFolder: isFolder))
        }
        return out.sorted { a, b in
            a.isFolder == b.isFolder
                ? a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
                : a.isFolder
        }
    }

    // MARK: Скачивание

    /// Качает трек в «Документы/Сеть» и отдаёт путь. Уже скачанный отдаёт сразу.
    func download(_ entry: Entry, done: @escaping (URL?, String?) -> Void) {
        let local = localURL(name: entry.name)
        if FileManager.default.fileExists(atPath: local.path) {
            done(local, nil)
            return
        }
        guard let url = url(for: entry) else {
            done(nil, "Непонятный адрес")
            return
        }
        downloading = entry.name
        problem = nil
        URLSession.shared.downloadTask(with: url) { [weak self] temp, response, error in
            // Файл переносим прямо здесь: как только обработчик вернётся,
            // система удалит временный файл, и до главной очереди он уже не
            // доживёт — скачивание падало именно на этом.
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            var failure: String?
            if let temp, error == nil, code == 200 {
                do {
                    try FileManager.default.createDirectory(at: Self.downloads,
                                                            withIntermediateDirectories: true)
                    try? FileManager.default.removeItem(at: local)
                    try FileManager.default.moveItem(at: temp, to: local)
                } catch {
                    failure = error.localizedDescription
                }
            } else {
                failure = error?.localizedDescription ?? "Сервер ответил \(code)"
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.downloading = nil
                if let failure {
                    self.problem = failure
                    done(nil, failure)
                } else {
                    done(local, nil)
                }
            }
        }.resume()
    }

    /// Что уже лежит на iPad из сети.
    func cachedFiles() -> [URL] {
        let fm = FileManager.default
        let list = (try? fm.contentsOfDirectory(at: Self.downloads,
                                                includingPropertiesForKeys: nil)) ?? []
        return list.filter { MusicLibrary.isAudio($0) }
            .sorted { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }
    }

    func removeCached(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
        objectWillChange.send()
    }
}
