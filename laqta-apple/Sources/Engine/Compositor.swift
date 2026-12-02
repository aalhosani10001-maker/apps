import AVFoundation
import CoreImage

/// طبقة مقطع داخل تعليمة الرسم
struct LayerSpec {
    let trackID: CMPersistentTrackID
    /// تحويل بإحداثيات الصورة (الأصل أسفل اليسار) من إطار المصدر إلى إطار الإخراج
    let transform: CGAffineTransform
    let color: ColorAdjust
}

/// نص جاهز كصورة مع توقيته وموضعه
struct OverlaySpec {
    let image: CGImage
    let start: Double
    let end: Double
    let center: CGPoint      // بإحداثيات الإخراج (الأصل أعلى اليسار)
    let fade: Bool
}

/// تعليمة لفترة زمنية: مقطع واحد، أو مقطعان أثناء انتقال، مع النصوص.
final class LaqtaInstruction: NSObject, AVVideoCompositionInstructionProtocol {
    let timeRange: CMTimeRange
    let enablePostProcessing = false
    let containsTweening = true
    let requiredSourceTrackIDs: [NSValue]?
    let passthroughTrackID = kCMPersistentTrackID_Invalid

    let a: LayerSpec?
    let b: LayerSpec?
    let transition: TransitionKind
    let overlays: [OverlaySpec]

    init(range: CMTimeRange, a: LayerSpec?, b: LayerSpec?, transition: TransitionKind, overlays: [OverlaySpec]) {
        timeRange = range
        self.a = a
        self.b = b
        self.transition = transition
        self.overlays = overlays
        requiredSourceTrackIDs = [a, b].compactMap { $0 }.map { NSNumber(value: $0.trackID) }
    }
}

/// راسم الإطارات: الألوان، الفلاتر، الانتقالات، والنصوص بمحرك الصور في النظام.
final class LaqtaCompositor: NSObject, AVVideoCompositing {
    private static let attrs: [String: Any] = [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](),
    ]
    let sourcePixelBufferAttributes: [String: Any]? = LaqtaCompositor.attrs
    let requiredPixelBufferAttributesForRenderContext: [String: Any] = LaqtaCompositor.attrs

    private let ctx = CIContext(options: [.cacheIntermediates: false])
    private let queue = DispatchQueue(label: "laqta.render", qos: .userInitiated)

    func renderContextChanged(_ newRenderContext: AVVideoCompositionRenderContext) {}
    func cancelAllPendingVideoCompositionRequests() {}

    func startRequest(_ req: AVAsynchronousVideoCompositionRequest) {
        queue.async { [self] in
            autoreleasepool {
                guard let ins = req.videoCompositionInstruction as? LaqtaInstruction,
                      let out = req.renderContext.newPixelBuffer() else {
                    req.finish(with: NSError(domain: "laqta", code: 10))
                    return
                }
                let size = req.renderContext.size
                let frame = CGRect(origin: .zero, size: size)
                let t = req.compositionTime.seconds
                var img = CIImage(color: .black).cropped(to: frame)

                let ia = ins.a.flatMap { layer($0, req, frame) }
                let ib = ins.b.flatMap { layer($0, req, frame) }
                if let ia, let ib {
                    let r = ins.timeRange
                    let p = max(0, min(1, (t - r.start.seconds) / max(0.001, r.duration.seconds)))
                    img = Effects.transition(ins.transition, from: ia, to: ib, progress: p, frame: frame).composited(over: img)
                } else if let one = ia ?? ib {
                    img = one.composited(over: img)
                }

                for o in ins.overlays where t >= o.start && t < o.end {
                    var alpha = 1.0
                    if o.fade {
                        let f = min(0.35, (o.end - o.start) / 4)
                        alpha = min(1, (t - o.start) / f, (o.end - t) / f)
                    }
                    var ov = CIImage(cgImage: o.image)
                    let w = ov.extent.width, h = ov.extent.height
                    ov = ov.transformed(by: CGAffineTransform(translationX: o.center.x - w / 2,
                                                              y: size.height - o.center.y - h / 2))
                    if alpha < 0.999 { ov = Effects.withAlpha(ov, alpha) }
                    img = ov.composited(over: img)
                }

                ctx.render(img.cropped(to: frame), to: out, bounds: frame, colorSpace: CGColorSpaceCreateDeviceRGB())
                req.finish(withComposedVideoFrame: out)
            }
        }
    }

    private func layer(_ l: LayerSpec, _ req: AVAsynchronousVideoCompositionRequest, _ frame: CGRect) -> CIImage? {
        guard let pb = req.sourceFrame(byTrackID: l.trackID) else { return nil }
        let src = CIImage(cvPixelBuffer: pb).transformed(by: l.transform).cropped(to: frame)
        return Effects.color(src, l.color).cropped(to: frame)
    }
}

/// تأثيرات الصورة المشتركة (تُستخدم أيضاً لمعاينة الفلاتر في نافذة الألوان)
enum Effects {
    static func color(_ input: CIImage, _ c: ColorAdjust) -> CIImage {
        guard !c.isIdentity else { return input }
        var img = input
        if c.brightness != 0 || c.contrast != 0 || c.saturation != 0 {
            img = img.applyingFilter("CIColorControls", parameters: [
                kCIInputBrightnessKey: c.brightness * 0.25,
                kCIInputContrastKey: 1 + c.contrast * 0.5,
                kCIInputSaturationKey: 1 + c.saturation,
            ])
        }
        if c.warmth != 0 {
            let w = CGFloat(c.warmth) * 0.12
            img = img.applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 1 + w, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: 1 + w * 0.2, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: 1 - w, w: 0),
            ])
        }
        if !c.filter.isEmpty, CIFilter(name: c.filter) != nil {
            let f = img.applyingFilter(c.filter)
            img = c.intensity >= 0.999 ? f : dissolve(img, f, c.intensity)
        }
        if c.vignette > 0 {
            img = img.applyingFilter("CIVignette", parameters: [
                kCIInputIntensityKey: c.vignette * 1.6,
                kCIInputRadiusKey: max(input.extent.width, input.extent.height) * 0.9,
            ])
        }
        return img
    }

    static func dissolve(_ a: CIImage, _ b: CIImage, _ p: Double) -> CIImage {
        a.applyingFilter("CIDissolveTransition", parameters: [kCIInputTargetImageKey: b, kCIInputTimeKey: p])
    }

    static func withAlpha(_ img: CIImage, _ a: Double) -> CIImage {
        img.applyingFilter("CIColorMatrix", parameters: ["inputAVector": CIVector(x: 0, y: 0, z: 0, w: CGFloat(a))])
    }

    private static func smooth(_ p: Double) -> Double { p * p * (3 - 2 * p) }

    static func transition(_ kind: TransitionKind, from a: CIImage, to b: CIImage, progress raw: Double, frame: CGRect) -> CIImage {
        let p = smooth(raw)
        let w = frame.width, h = frame.height
        let black = CIImage(color: .black).cropped(to: frame)
        switch kind {
        case .none:
            return raw < 0.5 ? a : b
        case .fade:
            return dissolve(a, b, p)
        case .black, .white:
            let mid = kind == .black ? black : CIImage(color: .white).cropped(to: frame)
            return p < 0.5 ? dissolve(a, mid, p * 2) : dissolve(mid, b, (p - 0.5) * 2)
        case .slideLeft:
            let oa = a.transformed(by: CGAffineTransform(translationX: -w * p, y: 0))
            let ob = b.transformed(by: CGAffineTransform(translationX: w * (1 - p), y: 0))
            return ob.composited(over: oa).cropped(to: frame)
        case .slideRight:
            let oa = a.transformed(by: CGAffineTransform(translationX: w * p, y: 0))
            let ob = b.transformed(by: CGAffineTransform(translationX: -w * (1 - p), y: 0))
            return ob.composited(over: oa).cropped(to: frame)
        case .slideUp:
            let oa = a.transformed(by: CGAffineTransform(translationX: 0, y: h * p))
            let ob = b.transformed(by: CGAffineTransform(translationX: 0, y: -h * (1 - p)))
            return ob.composited(over: oa).cropped(to: frame)
        case .zoom:
            let s = 1 + 0.35 * p
            let za = a.transformed(by: CGAffineTransform(translationX: -w / 2, y: -h / 2)
                .concatenating(CGAffineTransform(scaleX: s, y: s))
                .concatenating(CGAffineTransform(translationX: w / 2, y: h / 2))).cropped(to: frame)
            return dissolve(za, b, p)
        case .wipe:
            let part = b.cropped(to: CGRect(x: w * (1 - p), y: 0, width: w * p, height: h))
            return part.composited(over: a)
        case .blur:
            let r = 30 * (1 - abs(p - 0.5) * 2)
            let ba = a.clampedToExtent().applyingGaussianBlur(sigma: r).cropped(to: frame)
            let bb = b.clampedToExtent().applyingGaussianBlur(sigma: r).cropped(to: frame)
            return dissolve(ba, bb, p)
        }
    }
}
