import AppKit
import SwiftUI

/// Icons and screenshots from the website, loaded once and kept: in memory for this run and on disk between
/// runs, so pages don't flicker through placeholders every time they appear.
@MainActor
final class ImageCache {
    static let shared = ImageCache()

    /// Bounded: a full-size screenshot takes about 20 MB once drawn. What's on screen is held by its view.
    private let memory: NSCache<NSURL, NSImage> = {
        let cache = NSCache<NSURL, NSImage>()
        cache.totalCostLimit = 256 << 20
        return cache
    }()
    private var loading: [URL: Task<NSImage?, Never>] = [:]
    private let session: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.urlCache = URLCache(memoryCapacity: 16 << 20, diskCapacity: 256 << 20,
                                          directory: FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
                                              .appendingPathComponent("com.macloving.manager/Images"))
        configuration.requestCachePolicy = .returnCacheDataElseLoad
        return URLSession(configuration: configuration)
    }()

    func cached(_ url: URL) -> NSImage? { memory.object(forKey: url as NSURL) }

    func image(_ url: URL) async -> NSImage? {
        if let image = cached(url) { return image }
        if let task = loading[url] { return await task.value }
        let session = session
        let task = Task<NSImage?, Never> {
            guard let (data, response) = try? await session.data(from: url),
                  (response as? HTTPURLResponse)?.statusCode ?? 200 == 200 else { return nil }
            return NSImage(data: data)
        }
        loading[url] = task
        let image = await task.value
        loading[url] = nil
        if let image {
            let pixels = image.representations.first.map { $0.pixelsWide * $0.pixelsHigh } ?? 0
            memory.setObject(image, forKey: url as NSURL, cost: max(pixels, 1) * 4)
        }
        return image
    }

    /// Loads every image before something needs them at once (offscreen snapshots).
    func preload(_ urls: [URL]) async {
        await withTaskGroup(of: Void.self) { group in
            for url in Set(urls) { group.addTask { _ = await self.image(url) } }
        }
    }
}

/// An image from the website, with a placeholder while it loads (and if it can't).
struct RemoteImage<Placeholder: View>: View {
    let url: URL?
    var contentMode: ContentMode = .fit
    @ViewBuilder var placeholder: Placeholder

    @State private var image: NSImage?

    var body: some View {
        Group {
            if let image = image ?? url.flatMap({ ImageCache.shared.cached($0) }) {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: contentMode)
            } else {
                placeholder
            }
        }
        .task(id: url) {
            guard let url else { image = nil; return }
            image = await ImageCache.shared.image(url)
        }
    }
}
