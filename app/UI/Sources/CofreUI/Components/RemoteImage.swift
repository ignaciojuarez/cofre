#if canImport(UIKit)
    import ImageIO
    import SwiftUI
    import UIKit

    /// Remote images, downloaded once and decoded off the main thread at the size they're shown. `AsyncImage` keeps no
    /// memory cache and decodes full-size images on the main thread, so every icon scrolled back into the mod list
    /// was fetched and decoded again, which made scrolling choppy.
    @MainActor final class ImagePipeline {
        static let shared = ImagePipeline()
        private let cache = NSCache<NSString, UIImage>()
        private let localCache = NSCache<NSString, UIImage>()
        private var running: [NSString: Task<UIImage?, Never>] = [:]
        private let session: URLSession = {
            let config = URLSessionConfiguration.default
            config.urlCache = URLCache(memoryCapacity: 16 << 20, diskCapacity: 256 << 20)
            config.requestCachePolicy = .returnCacheDataElseLoad
            return URLSession(configuration: config)
        }()

        private init() {
            cache.totalCostLimit = 96 << 20
            localCache.totalCostLimit = 32 << 20
        }

        func cached(_ url: URL, maxPixels: Int) -> UIImage? { cache.object(forKey: key(url, maxPixels)) }

        func image(_ url: URL, maxPixels: Int) async -> UIImage? {
            let key = key(url, maxPixels)
            if let hit = cache.object(forKey: key) { return hit }
            // Rows that show the same icon share one download.
            if let task = running[key] { return await task.value }
            let session = session
            let task = Task.detached(priority: .userInitiated) { () -> UIImage? in
                guard let (data, _) = try? await session.data(from: url) else { return nil }
                return Self.decode(data, maxPixels: maxPixels)
            }
            running[key] = task
            let image = await task.value
            running[key] = nil
            if let image, let cg = image.cgImage {
                cache.setObject(image, forKey: key, cost: cg.bytesPerRow * cg.height)
            }
            return image
        }

        func cached(local key: String, maxPixels: Int) -> UIImage? { localCache.object(forKey: localKey(key, maxPixels)) }

        func image(_ data: Data, key: String, maxPixels: Int) async -> UIImage? {
            let cacheKey = localKey(key, maxPixels)
            if let hit = localCache.object(forKey: cacheKey) { return hit }
            let image = await Task.detached(priority: .userInitiated) { Self.decode(data, maxPixels: maxPixels) }.value
            if let image, let cg = image.cgImage {
                localCache.setObject(image, forKey: cacheKey, cost: cg.bytesPerRow * cg.height)
            }
            return image
        }

        /// Decoded now, never larger than `maxPixels` on its long side; smaller images keep their size.
        nonisolated static func decode(_ data: Data, maxPixels: Int) -> UIImage? {
            guard
                let source = CGImageSourceCreateWithData(
                    data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary)
            else { return nil }
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixels,
            ]
            return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary).map { UIImage(cgImage: $0) }
        }

        private func key(_ url: URL, _ maxPixels: Int) -> NSString { "\(maxPixels) \(url.absoluteString)" as NSString }
        private func localKey(_ key: String, _ maxPixels: Int) -> NSString { "local|\(maxPixels)|\(key)" as NSString }
    }

    /// A remote image, or `placeholder` until it arrives. `maxPoints` is the largest side it's drawn at.
    struct RemoteImage<Placeholder: View>: View {
        let url: URL
        let maxPoints: CGFloat
        var contentMode: ContentMode = .fit
        /// Pixel art (mod icons) stays sharp when it's drawn larger than it is.
        var pixelated = false
        @ViewBuilder var placeholder: () -> Placeholder
        @Environment(\.displayScale) private var scale
        @State private var loaded: (url: URL, image: UIImage)?

        var body: some View {
            let maxPixels = Int((maxPoints * scale).rounded(.up))
            Group {
                if let image = loaded?.url == url
                    ? loaded?.image : ImagePipeline.shared.cached(url, maxPixels: maxPixels)
                {
                    Image(uiImage: image).interpolation(pixelated ? .none : .high).resizable()
                        .aspectRatio(contentMode: contentMode)
                } else {
                    placeholder()
                }
            }
            .task(id: url) {
                if let image = await ImagePipeline.shared.image(url, maxPixels: maxPixels) { loaded = (url, image) }
            }
        }
    }

    extension LocalImage {
        /// Every byte: `Data.hashValue` reads only the first 80, which two same-size PNGs can share.
        static func key(_ data: Data) -> String {
            var h = Hasher()
            data.withUnsafeBytes { h.combine(bytes: $0) }
            return "\(data.count)-\(h.finalize())"
        }
    }

    /// PNG bytes we already have (a jar's icon, a server favicon, a world icon), decoded once off the main thread
    /// and cached, instead of `UIImage(data:)` on every redraw. `key` names the bytes; by default it's their hash.
    struct LocalImage<Placeholder: View>: View {
        let data: Data
        var key: String?
        let maxPoints: CGFloat
        var contentMode: ContentMode = .fill
        @ViewBuilder var placeholder: () -> Placeholder
        @Environment(\.displayScale) private var scale
        @State private var loaded: (key: String, image: UIImage)?

        var body: some View {
            let maxPixels = Int((maxPoints * scale).rounded(.up))
            let key = key ?? Self.key(data)
            Group {
                if let image = loaded?.key == key
                    ? loaded?.image : ImagePipeline.shared.cached(local: key, maxPixels: maxPixels)
                {
                    Image(uiImage: image).interpolation(.none).resizable().aspectRatio(contentMode: contentMode)
                } else {
                    placeholder()
                }
            }
            .task(id: key) {
                if let image = await ImagePipeline.shared.image(data, key: key, maxPixels: maxPixels) { loaded = (key, image) }
            }
        }
    }
#endif
