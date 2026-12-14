import AVFoundation
import SwiftUI

/// موجة الصوت (قمم الصوت 50 مرة في الثانية) لرسمها على الخط الزمني: ترى أين الكلام بعينك
actor WaveformCache {
    static let shared = WaveformCache()
    static let rate = 50.0
    private var cache: [String: [Float]] = [:]

    func peaks(_ url: URL) async -> [Float] {
        let key = url.lastPathComponent
        if let c = cache[key] { return c }
        let out = (try? await Self.read(url)) ?? []
        cache[key] = out
        return out
    }

    private static func read(_ url: URL) async throws -> [Float] {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else { return [] }
        let reader = try AVAssetReader(asset: asset)
        let sr = 8000.0
        let out = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: sr, AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsNonInterleaved: false,
            AVLinearPCMIsBigEndianKey: false,
        ])
        out.alwaysCopiesSampleData = false
        reader.add(out)
        guard reader.startReading() else { return [] }
        let per = Int(sr / rate)
        var peaks: [Float] = []
        var cur: Float = 0, n = 0
        while let sb = out.copyNextSampleBuffer() {
            guard let bb = CMSampleBufferGetDataBuffer(sb) else { continue }
            let len = CMBlockBufferGetDataLength(bb)
            var chunk = [Float](repeating: 0, count: len / 4)
            chunk.withUnsafeMutableBytes { _ = CMBlockBufferCopyDataBytes(bb, atOffset: 0, dataLength: len, destination: $0.baseAddress!) }
            for v in chunk {
                cur = max(cur, abs(v)); n += 1
                if n == per { peaks.append(cur); cur = 0; n = 0 }
            }
        }
        if n > 0 { peaks.append(cur) }
        // تطبيع حتى تظهر الأصوات الخافتة
        let top = max(0.05, peaks.max() ?? 1)
        return peaks.map { min(1, sqrt($0 / top)) }
    }
}

@MainActor
final class WaveStore: ObservableObject {
    @Published private(set) var peaks: [String: [Float]] = [:]
    private var pending: Set<String> = []

    func request(_ urls: [URL]) {
        for u in urls where peaks[u.lastPathComponent] == nil && !pending.contains(u.lastPathComponent) {
            pending.insert(u.lastPathComponent)
            Task {
                let p = await WaveformCache.shared.peaks(u)
                peaks[u.lastPathComponent] = p
                pending.remove(u.lastPathComponent)
            }
        }
    }
}
