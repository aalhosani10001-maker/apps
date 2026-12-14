import AVFoundation
import CoreGraphics
import SwiftUI
import ImageIO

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

    /// مقاس الإخراج: الضلع القصير = الدقة المختارة (720، 1080 …)
    static func renderSize(ratio: CGFloat, shortSide: CGFloat) -> CGSize {
        let r = ratio > 0 ? ratio : 9.0 / 16.0
        let w: CGFloat, h: CGFloat
        if r < 1 { w = shortSide; h = shortSide / r } else { h = shortSide; w = shortSide * r }
        func even(_ v: CGFloat) -> CGFloat { CGFloat(Int((v / 2).rounded()) * 2) }
        return CGSize(width: even(w), height: even(h))
    }

    /// وضع المقطع داخل الإطار (إحداثيات الأصل أعلى اليسار): ملاءمة أو ملء
    static func placement(natural: CGSize, pref: CGAffineTransform, render: CGSize, fill: Bool,
                          rotation: Int = 0, flip: Bool = false, zoom: Double = 1, offset: CGPoint = .zero) -> CGAffineTransform {
        let rect = CGRect(origin: .zero, size: natural).applying(pref)
        var t = pref.concatenating(CGAffineTransform(translationX: -rect.minX, y: -rect.minY))
        var ow = abs(rect.width), oh = abs(rect.height)
        if flip {
            t = t.concatenating(CGAffineTransform(scaleX: -1, y: 1)).concatenating(CGAffineTransform(translationX: ow, y: 0))
        }
        let q = ((rotation % 4) + 4) % 4
        if q != 0 {
            let r = CGAffineTransform(rotationAngle: CGFloat(q) * .pi / 2)
            let box = CGRect(x: 0, y: 0, width: ow, height: oh).applying(r)
            t = t.concatenating(r).concatenating(CGAffineTransform(translationX: -box.minX, y: -box.minY))
            ow = abs(box.width); oh = abs(box.height)
        }
        guard ow > 0, oh > 0 else { return t }
        let base = fill ? max(render.width / ow, render.height / oh) : min(render.width / ow, render.height / oh)
        let s = base * CGFloat(zoom)
        t = t.concatenating(CGAffineTransform(scaleX: s, y: s))
        t = t.concatenating(CGAffineTransform(translationX: (render.width - ow * s) / 2 + offset.x * render.width / 2,
                                              y: (render.height - oh * s) / 2 + offset.y * render.height / 2))
        return t
    }

    /// نفس الوضع لكن بإحداثيات محرك الصور (الأصل أسفل اليسار)
    static func ciPlacement(natural: CGSize, pref: CGAffineTransform, render: CGSize, fill: Bool,
                            rotation: Int = 0, flip: Bool = false, zoom: Double = 1, offset: CGPoint = .zero) -> CGAffineTransform {
        let flipSrc = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: natural.height)
        let flipDst = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: render.height)
        return flipSrc.concatenating(placement(natural: natural, pref: pref, render: render, fill: fill,
                                               rotation: rotation, flip: flip, zoom: zoom, offset: offset)).concatenating(flipDst)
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
        for t in project.texts { if let img = TextRender.cached(t, renderSize: size) { images[t.id] = img } }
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
            // الصوت المحسّن (إن وُجد) يحل محل صوت الملف بنفس التوقيت
            var audioAsset: AVURLAsset = asset
            if let af = clip.audioFile {
                let u = mediaFolder.appendingPathComponent(af)
                if FileManager.default.fileExists(atPath: u.path) { audioAsset = AVURLAsset(url: u) }
            }
            if !clip.isPhoto, let sa = try await audioAsset.loadTracks(withMediaType: .audio).first {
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
            let fillMode = clip.fill || (clip.track && !clip.trackX.isEmpty)
            var spec = LayerSpec(trackID: vTracks[k].trackID,
                                    transform: ciPlacement(natural: natural, pref: pref, render: render, fill: fillMode,
                                                           rotation: clip.rotation, flip: clip.flip, zoom: clip.zoom,
                                                           offset: CGPoint(x: clip.offsetX, y: clip.offsetY)),
                                    color: clip.color,
                                    bgTransform: ciPlacement(natural: natural, pref: pref, render: render, fill: true,
                                                             rotation: clip.rotation, flip: clip.flip),
                                    kenBurns: clip.kenBurns, start: ps[i].start, end: ps[i].end)
            spec.bokeh = clip.bokeh
            spec.flip = clip.flip
            if clip.track, !clip.trackX.isEmpty {
                spec.trackX = clip.trackX; spec.trackY = clip.trackY; spec.trackStep = clip.trackStep
                spec.srcStart = clip.start; spec.speed = clip.speed
                let o = orientedSize(natural, pref)
                let q = ((clip.rotation % 4) + 4) % 4
                let ow = q % 2 == 1 ? o.height : o.width, oh = q % 2 == 1 ? o.width : o.height
                let s = max(render.width / ow, render.height / oh) * CGFloat(clip.zoom)
                spec.contentSize = CGSize(width: ow * s, height: oh * s)
            }
            layers.append(spec)
        }

        // الطبقات: كل طبقة في مسار، والطبقات غير المتداخلة تتشارك المسار نفسه
        var textSizes: [UUID: CGSize] = [:]
        var layerSpecs: [LayerOverlay] = []
        var layerParams: [AVMutableAudioMixInputParameters] = []
        var lvTracks: [(track: AVMutableCompositionTrack, busy: Double)] = []
        var laTracks: [(track: AVMutableCompositionTrack, busy: Double, params: AVMutableAudioMixInputParameters)] = []
        let mainEnd = ps.last?.end ?? 0
        for L in project.layers where L.start < mainEnd - 0.05 {
            let url = mediaFolder.appendingPathComponent(L.fileName)
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            let asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
            guard let sv = try await asset.loadTracks(withMediaType: .video).first else { continue }
            let (natural, pref) = try await sv.load(.naturalSize, .preferredTransform)
            let len = min(L.duration, mainEnd - L.start)
            guard len > 0.05 else { continue }
            let vi: Int
            if let f = lvTracks.firstIndex(where: { $0.busy <= L.start + 0.001 }) { vi = f } else {
                let nt = try newTrack(.video)
                lvTracks.append((nt, 0)); vi = lvTracks.count - 1
            }
            let range = CMTimeRange(start: cm(L.srcStart), duration: cm(len))
            do { try lvTracks[vi].track.insertTimeRange(range, of: sv, at: cm(L.start)) } catch { continue }
            lvTracks[vi].busy = L.start + len
            let o = orientedSize(natural, pref)
            let fit = min(render.width / o.width, render.height / o.height)
            let fw = o.width * fit, fh = o.height * fit
            let k = CGFloat(L.scale) * render.width / max(1, fw)
            let tr = ciPlacement(natural: natural, pref: pref, render: render, fill: false, rotation: 0, flip: false)
                .concatenating(CGAffineTransform(translationX: -render.width / 2, y: -render.height / 2))
                .concatenating(CGAffineTransform(scaleX: k, y: k))
                .concatenating(CGAffineTransform(translationX: CGFloat(L.x) * render.width, y: render.height - CGFloat(L.y) * render.height))
            layerSpecs.append(LayerOverlay(trackID: lvTracks[vi].track.trackID, transform: tr, opacity: L.opacity,
                                           start: L.start, end: L.start + len))
            textSizes[L.id] = CGSize(width: CGFloat(L.scale), height: fh * k / render.height)
            // صوت الطبقة
            if !L.isPhoto, L.volume > 0.001, let sa = try? await asset.loadTracks(withMediaType: .audio).first {
                let ai: Int
                if let f = laTracks.firstIndex(where: { $0.busy <= L.start + 0.001 }) { ai = f } else {
                    let t = try newTrack(.audio)
                    laTracks.append((t, 0, AVMutableAudioMixInputParameters(track: t))); ai = laTracks.count - 1
                }
                if (try? laTracks[ai].track.insertTimeRange(range, of: sa, at: cm(L.start))) != nil {
                    laTracks[ai].busy = L.start + len
                    laTracks[ai].params.setVolume(L.volume, at: cm(L.start))
                }
            }
        }
        layerParams = laTracks.map(\.params)

        // النصوص
        var overlays: [OverlaySpec] = []
        for t in project.texts {
            guard let img = textImages[t.id] else { continue }
            overlays.append(OverlaySpec(image: img, start: t.start, end: t.end,
                                        center: CGPoint(x: t.x * render.width, y: t.y * render.height), anim: t.anim, opacity: 1))
            textSizes[t.id] = CGSize(width: CGFloat(img.width) / render.width, height: CGFloat(img.height) / render.height)
        }
        // الملصقات (شعار، صورة) فوق النصوص
        for s in project.stickers {
            let px = max(16, s.width * render.width)
            guard let src = CGImageSourceCreateWithURL(mediaFolder.appendingPathComponent(s.fileName) as CFURL, nil),
                  let img = CGImageSourceCreateThumbnailAtIndex(src, 0, [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: Int(px * max(1, CGFloat(s.aspect))),
                  ] as CFDictionary) else { continue }
            overlays.append(OverlaySpec(image: img, start: s.start, end: s.end,
                                        center: CGPoint(x: s.x * render.width, y: s.y * render.height),
                                        anim: s.anim, opacity: s.opacity))
            textSizes[s.id] = CGSize(width: CGFloat(img.width) / render.width, height: CGFloat(img.height) / render.height)
        }

        // تعليمات الرسم: فترة منفردة لكل مقطع ثم فترة انتقال مع التالي
        let total = comp.duration
        let bgc = Color.rgb(project.backgroundHex)
        let bgColor = CIColor(red: bgc.r, green: bgc.g, blue: bgc.b)
        var instrs: [LaqtaInstruction] = []
        var cursor = CMTime.zero
        func add(until end: CMTime, _ a: LayerSpec?, _ b: LayerSpec?, _ kind: TransitionKind) {
            let e = CMTimeMinimum(end, total)
            guard CMTimeCompare(e, cursor) > 0 else { return }
            instrs.append(LaqtaInstruction(range: CMTimeRange(start: cursor, end: e), a: a, b: b, transition: kind,
                                           overlays: overlays, background: project.background, bgColor: bgColor,
                                           layers: layerSpecs))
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
        mix.inputParameters = aParams + layerParams + musicParams
        return BuiltComposition(asset: comp, videoComposition: vc, audioMix: mix, renderSize: render, textSizes: textSizes)
    }
}

/// تحويل النص إلى صورة بخطوط النظام (العربي سليم ومتصل)
@MainActor
enum TextRender {
    /// ذاكرة لصور النصوص حتى لا تُعاد مع كل تعديل (مهم مع مئات أسطر الترجمة)
    @MainActor private static var cache: [String: CGImage] = [:]

    @MainActor static func cached(_ t: TextItem, renderSize: CGSize) -> CGImage? {
        let key = "\(t.text)|\(t.size)|\(t.colorHex)|\(t.style)|\(t.bold)|\(t.font)|\(Int(renderSize.width))x\(Int(renderSize.height))"
        if let img = cache[key] { return img }
        guard let img = image(t, renderSize: renderSize) else { return nil }
        if cache.count > 600 { cache.removeAll() }
        cache[key] = img
        return img
    }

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
        let fc = FontChoice.find(item.font)
        let name = item.bold ? fc.bold : fc.regular
        let font: Font = name.isEmpty ? .system(size: fontSize, weight: item.bold ? .heavy : .medium)
            : .custom(name, fixedSize: fontSize).weight(item.bold ? .heavy : .regular)
        Text(item.text.isEmpty ? " " : item.text)
            .font(font)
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
