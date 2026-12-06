import SwiftUI
import ImageIO

/// Bilder der Meldungen: verkleinert dekodiert (statt in voller Größe, oft 2000+ Pixel = 16 MB pro Bild im Speicher)
/// und in einem begrenzten Zwischenspeicher gehalten.
@MainActor
enum ImageMemory {
    static let cache: NSCache<NSURL, NSImage> = {
        let c = NSCache<NSURL, NSImage>()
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

    static func load(_ url: URL) async -> NSImage? {
        if let img = cache.object(forKey: url as NSURL) { return img }
        guard let (data, _) = try? await URLSession.shared.data(from: url) else { return nil }
        let cg = await Task.detached(priority: .utility) { downsample(data) }.value
        guard let cg else { return nil }
        let img = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        cache.setObject(img, forKey: url as NSURL, cost: cg.bytesPerRow * cg.height)
        return img
    }
}

struct CachedImage: View {
    let url: URL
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
            if let cached = ImageMemory.cache.object(forKey: url as NSURL) { image = cached; return }
            let img = await ImageMemory.load(url)
            withAnimation(Motion.fade) { image = img }
        }
    }
}
