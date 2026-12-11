import AVFoundation
import MediaPlayer
import SwiftUI
import UIKit

/// Обложки альбомов. Читаются из тегов самого файла, поэтому работают и для
/// медиатеки, и для папок, и для скачанного по сети. Раз прочитанное лежит в
/// кэше: список прокручивается без рывков, а память не растёт без предела.
enum Artwork {
    private static let cache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 200
        return c
    }()
    /// Файлы без обложки помним отдельно, чтобы не читать их снова и снова.
    /// NSCache потокобезопасен сам по себе, замок не нужен.
    private static let blank: NSCache<NSString, NSNumber> = {
        let c = NSCache<NSString, NSNumber>()
        c.countLimit = 2000
        return c
    }()

    static func cached(_ key: String) -> UIImage? {
        cache.object(forKey: key as NSString)
    }

    static func load(url: URL, scoped: Bool, key: String? = nil) async -> UIImage? {
        let id = key ?? url.absoluteString
        if let hit = cache.object(forKey: id as NSString) { return hit }
        if blank.object(forKey: id as NSString) != nil { return nil }

        var opened = false
        if scoped { opened = url.startAccessingSecurityScopedResource() }
        defer { if opened { url.stopAccessingSecurityScopedResource() } }

        let asset = AVURLAsset(url: url)
        guard let items = try? await asset.load(.commonMetadata) else { return nil }
        for item in items where item.commonKey == .commonKeyArtwork {
            if let data = try? await item.load(.dataValue),
               let image = UIImage(data: data) {
                cache.setObject(image, forKey: id as NSString)
                return image
            }
        }
        blank.setObject(1, forKey: id as NSString)
        return nil
    }

    /// Медиатека отдаёт обложку сразу, без чтения файла.
    static func fromLibrary(_ artwork: MPMediaItemArtwork?, key: String, side: CGFloat) -> UIImage? {
        if let hit = cache.object(forKey: key as NSString) { return hit }
        guard let image = artwork?.image(at: CGSize(width: side, height: side)) else { return nil }
        cache.setObject(image, forKey: key as NSString)
        return image
    }
}

/// Квадратик обложки: сам подгружает картинку, когда строка появилась.
struct Cover: View {
    @Environment(\.theme) var t
    let track: LibraryTrack?
    var image: UIImage?
    var side: CGFloat = 36
    var radius: CGFloat = 8
    var placeholder = "music.note"

    @State private var loaded: UIImage?

    var body: some View {
        ZStack {
            if let picture = image ?? loaded {
                Image(uiImage: picture)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                Image(systemName: placeholder)
                    .font(.system(size: side * 0.38, weight: .bold))
                    .foregroundColor(t.dim)
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: radius))
        .overlay(RoundedRectangle(cornerRadius: radius).stroke(t.line, lineWidth: 1))
        .background(RoundedRectangle(cornerRadius: radius).fill(t.inset))
        .task(id: track?.id) {
            guard image == nil, let track else { return }
            if let art = track.artwork {
                loaded = Artwork.fromLibrary(art, key: track.id, side: side * 3)
                return
            }
            if let hit = Artwork.cached(track.id) { loaded = hit; return }
            guard let url = track.url else { return }
            loaded = await Artwork.load(url: url, scoped: track.scoped, key: track.id)
        }
    }
}
