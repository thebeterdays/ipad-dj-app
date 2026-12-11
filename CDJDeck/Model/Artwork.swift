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

    /// Только для файлов без охраняемого доступа. Открывать и закрывать доступ
    /// здесь нельзя: закрытие отбирает его у загрузчика трека на полпути, и
    /// трек падает с ошибкой чтения. Обложку играющего трека читает сам
    /// загрузчик, внутри своего доступа.
    static func load(url: URL, key: String? = nil) async -> UIImage? {
        let id = key ?? url.absoluteString
        if let hit = cache.object(forKey: id as NSString) { return hit }
        if blank.object(forKey: id as NSString) != nil { return nil }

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

    /// Медиатека отдаёт обложку, не читая файл. Распаковка не на главном
    /// потоке: `image(at:)` разжимает картинку и на главном тормозит список.
    static func fromLibrary(_ artwork: MPMediaItemArtwork?, key: String, side: CGFloat) async -> UIImage? {
        if let hit = cache.object(forKey: key as NSString) { return hit }
        guard let artwork else { return nil }
        let size = CGSize(width: side, height: side)
        let image = await Task.detached(priority: .utility) { artwork.image(at: size) }.value
        if let image { cache.setObject(image, forKey: key as NSString) }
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
                loaded = await Artwork.fromLibrary(art, key: track.id, side: side * 3)
                return
            }
            if let hit = Artwork.cached(track.id) { loaded = hit; return }
            // Файлы из папок и «Файлов» читает только загрузчик трека: у них
            // охраняемый доступ, и второй читатель отбирает его у первого.
            guard !track.scoped, let url = track.url else { return }
            loaded = await Artwork.load(url: url, key: track.id)
        }
    }
}
