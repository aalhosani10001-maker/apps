import AVFoundation
import SwiftUI

/// صور مصغّرة للمقاطع مع ذاكرة مؤقتة.
actor ThumbnailCache {
    static let shared = ThumbnailCache()
    private var gens: [URL: AVAssetImageGenerator] = [:]
    private var cache: [String: CGImage] = [:]
    private var order: [String] = []

    static func key(_ url: URL, _ t: Double) -> String {
        "\(url.lastPathComponent)@\((t * 2).rounded() / 2)"
    }

    func image(url: URL, time: Double) async -> CGImage? {
        let q = (time * 2).rounded() / 2
        let key = Self.key(url, time)
        if let c = cache[key] { return c }
        let gen: AVAssetImageGenerator
        if let g = gens[url] {
            gen = g
        } else {
            let g = AVAssetImageGenerator(asset: AVURLAsset(url: url))
            g.appliesPreferredTrackTransform = true
            g.maximumSize = CGSize(width: 220, height: 220)
            g.requestedTimeToleranceBefore = CMTime(seconds: 0.4, preferredTimescale: 600)
            g.requestedTimeToleranceAfter = CMTime(seconds: 0.4, preferredTimescale: 600)
            gens[url] = g
            gen = g
        }
        guard let img = try? await gen.image(at: CMTime(seconds: q, preferredTimescale: 600)).image else { return nil }
        cache[key] = img
        order.append(key)
        if order.count > 800 { cache[order.removeFirst()] = nil }
        return img
    }
}

struct ThumbTile: View {
    let url: URL
    let time: Double
    @State private var img: CGImage?

    var body: some View {
        ZStack {
            Theme.panel2
            if let img {
                Image(decorative: img, scale: 1)
                    .resizable()
                    .scaledToFill()
            }
        }
        .clipped()
        .task(id: ThumbnailCache.key(url, time)) {
            img = await ThumbnailCache.shared.image(url: url, time: time)
        }
    }
}
