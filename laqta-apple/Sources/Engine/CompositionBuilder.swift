import AVFoundation
import CoreGraphics

/// نتيجة تجميع المشروع: تُستخدم للمعاينة وللتصدير معاً.
struct BuiltComposition {
    let asset: AVComposition
    let videoComposition: AVVideoComposition
    let audioMix: AVAudioMix
    let renderSize: CGSize
}

enum BuildError: LocalizedError {
    case empty
    case missing(String)
    var errorDescription: String? {
        switch self {
        case .empty: return "لا توجد مقاطع في المشروع"
        case .missing: return "أحد ملفات الفيديو مفقود من المشروع"
        }
    }
}

enum CompositionBuilder {

    static func orientedSize(_ natural: CGSize, _ t: CGAffineTransform) -> CGSize {
        let r = CGRect(origin: .zero, size: natural).applying(t)
        return CGSize(width: abs(r.width), height: abs(r.height))
    }

    /// مقاس الإخراج: الضلع القصير = الدقة المختارة (٧٢٠، ١٠٨٠ …)
    static func renderSize(ratio: CGFloat, shortSide: CGFloat) -> CGSize {
        let r = ratio > 0 ? ratio : 9.0 / 16.0
        let w: CGFloat, h: CGFloat
        if r < 1 { w = shortSide; h = shortSide / r } else { h = shortSide; w = shortSide * r }
        func even(_ v: CGFloat) -> CGFloat { CGFloat(Int((v / 2).rounded()) * 2) }
        return CGSize(width: even(w), height: even(h))
    }

    /// وضع المقطع داخل الإطار: ملاءمة (بحواف سوداء) أو ملء (قص الزائد)
    static func placement(natural: CGSize, pref: CGAffineTransform, render: CGSize, fill: Bool) -> CGAffineTransform {
        let rect = CGRect(origin: .zero, size: natural).applying(pref)
        var t = pref.concatenating(CGAffineTransform(translationX: -rect.minX, y: -rect.minY))
        let ow = abs(rect.width), oh = abs(rect.height)
        guard ow > 0, oh > 0 else { return t }
        let s = fill ? max(render.width / ow, render.height / oh) : min(render.width / ow, render.height / oh)
        t = t.concatenating(CGAffineTransform(scaleX: s, y: s))
        t = t.concatenating(CGAffineTransform(translationX: (render.width - ow * s) / 2,
                                              y: (render.height - oh * s) / 2))
        return t
    }

    /// نسبة المقطع الأول (لمقاس «الأصلي»)
    static func firstRatio(project: Project, mediaFolder: URL) async -> CGFloat {
        guard let c = project.clips.first,
              let tr = try? await AVURLAsset(url: mediaFolder.appendingPathComponent(c.fileName)).loadTracks(withMediaType: .video).first,
              let pair = try? await tr.load(.naturalSize, .preferredTransform) else { return 9.0 / 16.0 }
        let o = orientedSize(pair.0, pair.1)
        return o.height > 0 ? o.width / o.height : 9.0 / 16.0
    }

    static func build(project: Project, mediaFolder: URL,
                      shortSide: CGFloat, fps: Int32) async throws -> BuiltComposition {
        guard !project.clips.isEmpty else { throw BuildError.empty }
        let comp = AVMutableComposition()
        guard let vTrack = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid),
              let aTrack = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
        else { throw BuildError.empty }

        struct Seg { let at: CMTime; let natural: CGSize; let pref: CGAffineTransform; let fill: Bool; let volume: Float }
        var segs: [Seg] = []
        var cursor = CMTime.zero
        var ratio: CGFloat = 9.0 / 16.0
        var hasAudio = false

        for (i, clip) in project.clips.enumerated() {
            let url = mediaFolder.appendingPathComponent(clip.fileName)
            guard FileManager.default.fileExists(atPath: url.path) else { throw BuildError.missing(clip.fileName) }
            let asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
            guard let sv = try await asset.loadTracks(withMediaType: .video).first else { continue }
            let (natural, pref) = try await sv.load(.naturalSize, .preferredTransform)
            if i == 0 {
                let o = orientedSize(natural, pref)
                if o.height > 0 { ratio = o.width / o.height }
            }
            let range = CMTimeRange(start: CMTime(seconds: clip.start, preferredTimescale: 600),
                                    end: CMTime(seconds: clip.end, preferredTimescale: 600))
            guard range.duration.seconds > 0.01 else { continue }
            try vTrack.insertTimeRange(range, of: sv, at: cursor)
            if let sa = try await asset.loadTracks(withMediaType: .audio).first {
                do { try aTrack.insertTimeRange(range, of: sa, at: cursor); hasAudio = true }
                catch { Diag.shared.log("تعذر إدراج صوت المقطع \(i): \(error)") }
            }
            var segDur = range.duration
            if abs(clip.speed - 1) > 0.001 {
                let scaled = CMTimeMultiplyByFloat64(range.duration, multiplier: 1.0 / clip.speed)
                comp.scaleTimeRange(CMTimeRange(start: cursor, duration: range.duration), toDuration: scaled)
                segDur = scaled
            }
            segs.append(Seg(at: cursor, natural: natural, pref: pref, fill: clip.fill, volume: clip.volume))
            cursor = CMTimeAdd(cursor, segDur)
        }
        guard !segs.isEmpty else { throw BuildError.empty }
        if !hasAudio { comp.removeTrack(aTrack) }

        let render = renderSize(ratio: project.aspect.ratio(original: ratio), shortSide: shortSide)
        let instr = AVMutableVideoCompositionInstruction()
        instr.timeRange = CMTimeRange(start: .zero, duration: cursor)
        instr.backgroundColor = CGColor(red: 0, green: 0, blue: 0, alpha: 1)
        let layer = AVMutableVideoCompositionLayerInstruction(assetTrack: vTrack)
        for s in segs {
            layer.setTransform(placement(natural: s.natural, pref: s.pref, render: render, fill: s.fill), at: s.at)
        }
        instr.layerInstructions = [layer]

        let vc = AVMutableVideoComposition()
        vc.renderSize = render
        vc.frameDuration = CMTime(value: 1, timescale: fps)
        vc.instructions = [instr]

        let mix = AVMutableAudioMix()
        if hasAudio {
            let p = AVMutableAudioMixInputParameters(track: aTrack)
            for s in segs { p.setVolume(s.volume, at: s.at) }
            mix.inputParameters = [p]
        }
        return BuiltComposition(asset: comp, videoComposition: vc, audioMix: mix, renderSize: render)
    }
}
