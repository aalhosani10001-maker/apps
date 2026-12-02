import AVFoundation
import CoreGraphics
import SwiftUI

/// نتيجة تجميع المشروع: تُستخدم للمعاينة والتصدير والصورة الثابتة.
struct BuiltComposition {
    let asset: AVComposition
    let videoComposition: AVVideoComposition
    let audioMix: AVAudioMix
    let renderSize: CGSize
    /// أحجام النصوص نسبةً لإطار الإخراج (لتحريكها فوق المعاينة)
    let textSizes: [UUID: CGSize]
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

    /// وضع المقطع داخل الإطار (إحداثيات الأصل أعلى اليسار): ملاءمة أو ملء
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

    /// نفس الوضع لكن بإحداثيات محرك الصور (الأصل أسفل اليسار)
    static func ciPlacement(natural: CGSize, pref: CGAffineTransform, render: CGSize, fill: Bool) -> CGAffineTransform {
        let flipSrc = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: natural.height)
        let flipDst = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: render.height)
        return flipSrc.concatenating(placement(natural: natural, pref: pref, render: render, fill: fill)).concatenating(flipDst)
    }

    /// نسبة المقطع الأول (لمقاس «الأصلي»)
    static func firstRatio(project: Project, mediaFolder: URL) async -> CGFloat {
        guard let c = project.clips.first,
              let tr = try? await AVURLAsset(url: mediaFolder.appendingPathComponent(c.fileName)).loadTracks(withMediaType: .video).first,
              let pair = try? await tr.load(.naturalSize, .preferredTransform) else { return 9.0 / 16.0 }
        let o = orientedSize(pair.0, pair.1)
        return o.height > 0 ? o.width / o.height : 9.0 / 16.0
    }

    static func outputSize(project: Project, mediaFolder: URL, shortSide: CGFloat) async -> CGSize {
        let r = await firstRatio(project: project, mediaFolder: mediaFolder)
        return renderSize(ratio: project.aspect.ratio(original: r), shortSide: shortSide)
    }

    /// الطريق الكامل: المقاس ← صور النصوص ← التجميع
    @MainActor
    static func make(project: Project, mediaFolder: URL, shortSide: CGFloat, fps: Int32) async throws -> BuiltComposition {
        let size = await outputSize(project: project, mediaFolder: mediaFolder, shortSide: shortSide)
        var images: [UUID: CGImage] = [:]
        for t in project.texts { if let img = TextRender.image(t, renderSize: size) { images[t.id] = img } }
        return try await build(project: project, mediaFolder: mediaFolder, render: size, fps: fps, textImages: images)
    }

    static func build(project: Project, mediaFolder: URL, render: CGSize, fps: Int32,
                      textImages: [UUID: CGImage]) async throws -> BuiltComposition {
        guard !project.clips.isEmpty else { throw BuildError.empty }
        let comp = AVMutableComposition()
        func newTrack(_ t: AVMediaType) throws -> AVMutableCompositionTrack {
            guard let tr = comp.addMutableTrack(withMediaType: t, preferredTrackID: kCMPersistentTrackID_Invalid) else { throw BuildError.empty }
            return tr
        }
        let vTracks = [try newTrack(.video), try newTrack(.video)]
        let aTracks = [try newTrack(.audio), try newTrack(.audio)]
        let ps = project.placements
        func cm(_ s: Double) -> CMTime { CMTime(seconds: s, preferredTimescale: 600) }

        var layers: [LayerSpec?] = []
        var aParams = aTracks.map { AVMutableAudioMixInputParameters(track: $0) }
        var audioUsed = [false, false]

        for (i, clip) in project.clips.enumerated() {
            let k = i % 2
            let url = mediaFolder.appendingPathComponent(clip.fileName)
            guard FileManager.default.fileExists(atPath: url.path) else { throw BuildError.missing(clip.fileName) }
            let asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
            guard let sv = try await asset.loadTracks(withMediaType: .video).first else { layers.append(nil); continue }
            let (natural, pref) = try await sv.load(.naturalSize, .preferredTransform)
            let src = CMTimeRange(start: cm(clip.start), end: cm(clip.end))
            let at = cm(ps[i].start)
            let target = cm(ps[i].duration)
            try vTracks[k].insertTimeRange(src, of: sv, at: at)
            if abs(clip.speed - 1) > 0.001 {
                vTracks[k].scaleTimeRange(CMTimeRange(start: at, duration: src.duration), toDuration: target)
            }
            if !clip.isPhoto, let sa = try await asset.loadTracks(withMediaType: .audio).first {
                do {
                    try aTracks[k].insertTimeRange(src, of: sa, at: at)
                    if abs(clip.speed - 1) > 0.001 {
                        aTracks[k].scaleTimeRange(CMTimeRange(start: at, duration: src.duration), toDuration: target)
                    }
                    audioUsed[k] = true
                    let dIn = i > 0 ? ps[i - 1].transOut : 0
                    let dOut = ps[i].transOut
                    if dIn > 0 {
                        aParams[k].setVolumeRamp(fromStartVolume: 0, toEndVolume: clip.volume,
                                                 timeRange: CMTimeRange(start: at, duration: cm(dIn)))
                    } else {
                        aParams[k].setVolume(clip.volume, at: at)
                    }
                    if dOut > 0 {
                        aParams[k].setVolumeRamp(fromStartVolume: clip.volume, toEndVolume: 0,
                                                 timeRange: CMTimeRange(start: cm(ps[i].end - dOut), duration: cm(dOut)))
                    }
                } catch { Diag.shared.log("تعذر إدراج صوت المقطع \(i): \(error)") }
            }
            layers.append(LayerSpec(trackID: vTracks[k].trackID,
                                    transform: ciPlacement(natural: natural, pref: pref, render: render, fill: clip.fill),
                                    color: clip.color))
        }

        // النصوص
        var overlays: [OverlaySpec] = []
        var textSizes: [UUID: CGSize] = [:]
        for t in project.texts {
            guard let img = textImages[t.id] else { continue }
            overlays.append(OverlaySpec(image: img, start: t.start, end: t.end,
                                        center: CGPoint(x: t.x * render.width, y: t.y * render.height), fade: t.fade))
            textSizes[t.id] = CGSize(width: CGFloat(img.width) / render.width, height: CGFloat(img.height) / render.height)
        }

        // تعليمات الرسم: فترة منفردة لكل مقطع ثم فترة انتقال مع التالي
        let total = comp.duration
        var instrs: [LaqtaInstruction] = []
        var cursor = CMTime.zero
        func add(until end: CMTime, _ a: LayerSpec?, _ b: LayerSpec?, _ kind: TransitionKind) {
            let e = CMTimeMinimum(end, total)
            guard CMTimeCompare(e, cursor) > 0 else { return }
            instrs.append(LaqtaInstruction(range: CMTimeRange(start: cursor, end: e), a: a, b: b, transition: kind, overlays: overlays))
            cursor = e
        }
        for i in project.clips.indices {
            let last = i == project.clips.count - 1
            let soloEnd = last ? total : cm(ps[i].end - ps[i].transOut)
            add(until: soloEnd, layers[i], nil, .none)
            if !last, ps[i].transOut > 0 {
                add(until: cm(ps[i].end), layers[i], layers[i + 1], project.clips[i].transition.kind)
            }
        }
        if CMTimeCompare(cursor, total) < 0 { add(until: total, layers.last ?? nil, nil, .none) }
        guard !instrs.isEmpty else { throw BuildError.empty }

        // الموسيقى
        var musicParams: [AVMutableAudioMixInputParameters] = []
        let videoEnd = total.seconds
        for m in project.audios where m.start < videoEnd - 0.05 {
            let url = mediaFolder.appendingPathComponent(m.fileName)
            guard let sa = try? await AVURLAsset(url: url).loadTracks(withMediaType: .audio).first else { continue }
            let len = min(m.duration, videoEnd - m.start)
            guard len > 0.05 else { continue }
            let tr = try newTrack(.audio)
            do {
                try tr.insertTimeRange(CMTimeRange(start: cm(m.sourceStart), duration: cm(len)), of: sa, at: cm(m.start))
            } catch { comp.removeTrack(tr); continue }
            let p = AVMutableAudioMixInputParameters(track: tr)
            let fi = min(m.fadeIn, len / 2), fo = min(m.fadeOut, len / 2)
            if fi > 0 {
                p.setVolumeRamp(fromStartVolume: 0, toEndVolume: m.volume, timeRange: CMTimeRange(start: cm(m.start), duration: cm(fi)))
            } else { p.setVolume(m.volume, at: cm(m.start)) }
            if fo > 0 {
                p.setVolumeRamp(fromStartVolume: m.volume, toEndVolume: 0,
                                timeRange: CMTimeRange(start: cm(m.start + len - fo), duration: cm(fo)))
            }
            musicParams.append(p)
        }

        for k in [1, 0] where !audioUsed[k] {
            comp.removeTrack(aTracks[k])
            aParams.remove(at: k)
        }
        if project.clips.count < 2 { comp.removeTrack(vTracks[1]) }

        let vc = AVMutableVideoComposition()
        vc.customVideoCompositorClass = LaqtaCompositor.self
        vc.renderSize = render
        vc.frameDuration = CMTime(value: 1, timescale: fps)
        vc.instructions = instrs

        let mix = AVMutableAudioMix()
        mix.inputParameters = aParams + musicParams
        return BuiltComposition(asset: comp, videoComposition: vc, audioMix: mix, renderSize: render, textSizes: textSizes)
    }
}

/// تحويل النص إلى صورة بخطوط النظام (العربي سليم ومتصل)
@MainActor
enum TextRender {
    static func image(_ t: TextItem, renderSize: CGSize) -> CGImage? {
        let short = min(renderSize.width, renderSize.height)
        let fs = max(8, short * CGFloat(t.size))
        let r = ImageRenderer(content: TextBadge(item: t, fontSize: fs, maxWidth: renderSize.width * 0.9))
        r.scale = 1
        r.isOpaque = false
        r.proposedSize = ProposedViewSize(width: renderSize.width * 0.92, height: nil)
        return r.cgImage
    }
}

struct TextBadge: View {
    let item: TextItem
    let fontSize: CGFloat
    let maxWidth: CGFloat

    var body: some View {
        let color = Color(hex: item.colorHex)
        let o = max(1, fontSize * 0.045)
        let outline: Color = item.style == .outline ? .black : .clear
        Text(item.text.isEmpty ? " " : item.text)
            .font(.system(size: fontSize, weight: item.bold ? .heavy : .medium))
            .multilineTextAlignment(.center)
            .foregroundStyle(color)
            .shadow(color: item.style == .shadow ? .black.opacity(0.75) : .clear, radius: fontSize * 0.08, x: 0, y: fontSize * 0.04)
            .shadow(color: outline, radius: 0, x: o, y: 0)
            .shadow(color: outline, radius: 0, x: -o, y: 0)
            .shadow(color: outline, radius: 0, x: 0, y: o)
            .shadow(color: outline, radius: 0, x: 0, y: -o)
            .padding(.horizontal, fontSize * 0.4)
            .padding(.vertical, fontSize * 0.18)
            .background(
                RoundedRectangle(cornerRadius: fontSize * 0.28)
                    .fill(item.style == .box ? Color.black.opacity(0.6) : Color.clear)
            )
            .frame(maxWidth: maxWidth)
            .fixedSize(horizontal: false, vertical: true)
            .padding(fontSize * 0.15)
            .environment(\.layoutDirection, .rightToLeft)
    }
}
