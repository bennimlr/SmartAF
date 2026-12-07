import SwiftUI
import ImageIO

/// Bilder der Meldungen: verkleinert dekodiert (statt in voller Größe, oft 2000+ Pixel = 16 MB pro Bild im Speicher)
/// und in einem begrenzten Zwischenspeicher gehalten.
@MainActor
enum ImageMemory {
    static let cache: NSCache<NSString, NSImage> = {
        let c = NSCache<NSString, NSImage>()
        c.totalCostLimit = 120 << 20   // höchstens ca. 120 MB dekodierte Bilder
        c.countLimit = 300
        return c
    }()

    /// Längste Seite in Pixeln (reicht für Karten bis ca. 600 Punkte auf Retina)
    nonisolated static let maxPixel = 1200

    nonisolated static func downsample(_ data: Data, maxPixel: Int = maxPixel) -> CGImage? {
        guard let src = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ]
        return CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary)
    }

    static func key(_ url: URL, _ maxPixel: Int) -> NSString { "\(maxPixel)|\(url.absoluteString)" as NSString }

    static func load(_ url: URL, maxPixel: Int = maxPixel) async -> NSImage? {
        if let img = cache.object(forKey: key(url, maxPixel)) { return img }
        guard let (data, _) = try? await URLSession.shared.data(from: url) else { return nil }
        let cg = await Task.detached(priority: .utility) { downsample(data, maxPixel: maxPixel) }.value
        guard let cg else { return nil }
        let img = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        cache.setObject(img, forKey: key(url, maxPixel), cost: cg.bytesPerRow * cg.height)
        return img
    }

    /// Bereits gesuchte Hauptbilder von Artikelseiten (nil = keins gefunden)
    private static var pageImages: [URL: URL?] = [:]

    /// Größeres Bild von der Artikelseite selbst, wenn das Feed-Bild zu klein ist
    static func pageImage(for page: URL) async -> URL? {
        if let known = pageImages[page] { return known }
        guard page.host() != "news.google.com" else { return nil }
        var req = URLRequest(url: page, timeoutInterval: 12)
        req.setValue("text/html", forHTTPHeaderField: "Accept")
        var found: URL?
        if let (data, _) = try? await URLSession.shared.data(for: req) {
            // Die Meta-Angaben stehen im Kopf; mehr als die ersten 400 KB braucht es nicht
            let head = String(decoding: data.prefix(400_000), as: UTF8.self)
            found = ImageSize.pageImage(in: head, base: page)
        }
        pageImages[page] = found
        return found
    }
}

struct CachedImage: View {
    let url: URL
    /// Längste Seite beim Dekodieren; große Titelbilder brauchen mehr
    var maxPixel = ImageMemory.maxPixel
    /// Artikelseite: ist das Feed-Bild schmaler als `minWidth` Pixel, wird ihr Hauptbild geladen
    var page: URL? = nil
    var minWidth = 0
    @State private var image: NSImage?

    var body: some View {
        ZStack {
            if let image {
                Image(nsImage: image).resizable().scaledToFill().transition(.opacity)
            } else {
                Color.clear
            }
        }
        .task(id: url) {
            if let cached = ImageMemory.cache.object(forKey: ImageMemory.key(url, maxPixel)) { image = cached } else {
                let img = await ImageMemory.load(url, maxPixel: maxPixel)
                withAnimation(Motion.fade) { image = img }
            }
            guard let page, minWidth > 0, (image?.size.width ?? 0) < CGFloat(minWidth),
                  let better = await ImageMemory.pageImage(for: page), better != url,
                  let big = await ImageMemory.load(better, maxPixel: maxPixel),
                  big.size.width > (image?.size.width ?? 0) else { return }
            withAnimation(Motion.fade) { image = big }
        }
    }
}
