import AVFoundation
import CoreImage
import Vision

/// طبقة مقطع داخل تعليمة الرسم
struct LayerSpec {
    let trackID: CMPersistentTrackID
    /// تحويل بإحداثيات الصورة (الأصل أسفل اليسار) من إطار المصدر إلى إطار الإخراج
    let transform: CGAffineTransform
    let color: ColorAdjust
    /// تحويل الملء للخلفية الضبابية
    let bgTransform: CGAffineTransform
    let kenBurns: Bool
    let start: Double
    let end: Double
    /// ضبابية الخلفية حول الأشخاص
    var bokeh: Double = 0
    /// تتبع الوجه
    var trackX: [Double] = []
    var trackY: [Double] = []
    var trackStep = 0.25
    var srcStart = 0.0
    var speed = 1.0
    var contentSize = CGSize.zero
    var flip = false
}

/// طبقة فيديو أو صورة فوق المشهد الرئيسي
struct LayerOverlay {
    let trackID: CMPersistentTrackID
    let transform: CGAffineTransform   // من إطار المصدر إلى موضعها في الإخراج
    let opacity: Double
    let start: Double
    let end: Double
}

/// نص جاهز كصورة مع توقيته وموضعه
struct OverlaySpec {
    let image: CGImage
    let start: Double
    let end: Double
    let center: CGPoint      // بإحداثيات الإخراج (الأصل أعلى اليسار)
    let anim: OverlayAnim
    let opacity: Double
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
    let background: BackgroundKind
    let bgColor: CIColor
    let layers: [LayerOverlay]

    init(range: CMTimeRange, a: LayerSpec?, b: LayerSpec?, transition: TransitionKind, overlays: [OverlaySpec],
         background: BackgroundKind, bgColor: CIColor, layers: [LayerOverlay] = []) {
        timeRange = range
        self.layers = layers
        self.background = background
        self.bgColor = bgColor
        self.a = a
        self.b = b
        self.transition = transition
        self.overlays = overlays
        let ids = [a, b].compactMap { $0 }.map(\.trackID) + layers.map(\.trackID)
        requiredSourceTrackIDs = Array(Set(ids)).map { NSNumber(value: $0) }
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

    private lazy var segRequest: VNGeneratePersonSegmentationRequest = {
        let r = VNGeneratePersonSegmentationRequest()
        r.qualityLevel = .balanced
        r.outputPixelFormat = kCVPixelFormatType_OneComponent8
        return r
    }()

    /// قناع الأشخاص في الإطار (يُتجاهل إذا لم يظهر شخص)
    private func personMask(_ pb: CVPixelBuffer) -> CIImage? {
        let h = VNImageRequestHandler(cvPixelBuffer: pb, options: [:])
        guard (try? h.perform([segRequest])) != nil,
              let m = segRequest.results?.first?.pixelBuffer else { return nil }
        let img = CIImage(cvPixelBuffer: m)
        // تجاهل الإطارات التي لا شخص فيها حتى لا تتضبب الصورة كلها
        let avg = img.applyingFilter("CIAreaAverage", parameters: [kCIInputExtentKey: CIVector(cgRect: img.extent)])
        var px = [UInt8](repeating: 0, count: 4)
        ctx.render(avg, toBitmap: &px, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                   format: .RGBA8, colorSpace: nil)
        return px[0] < 3 ? nil : img
    }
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

                let ia = ins.a.flatMap { layer($0, ins, req, frame, t) }
                let ib = ins.b.flatMap { layer($0, ins, req, frame, t) }
                if let ia, let ib {
                    let r = ins.timeRange
                    let p = max(0, min(1, (t - r.start.seconds) / max(0.001, r.duration.seconds)))
                    img = Effects.transition(ins.transition, from: ia, to: ib, progress: p, frame: frame).composited(over: img)
                } else if let one = ia ?? ib {
                    img = one.composited(over: img)
                }

                // الطبقات فوق المشهد الرئيسي (بترتيب إضافتها)
                for l in ins.layers where t >= l.start && t < l.end {
                    guard let pb = req.sourceFrame(byTrackID: l.trackID) else { continue }
                    var li = CIImage(cvPixelBuffer: pb).transformed(by: l.transform)
                    if l.opacity < 0.999 { li = Effects.withAlpha(li, l.opacity) }
                    img = li.composited(over: img)
                }

                for o in ins.overlays where t >= o.start && t < o.end {
                    img = Effects.overlay(o, t: t, frameHeight: size.height).composited(over: img)
                }

                ctx.render(img.cropped(to: frame), to: out, bounds: frame, colorSpace: CGColorSpaceCreateDeviceRGB())
                req.finish(withComposedVideoFrame: out)
            }
        }
    }

    private func layer(_ l: LayerSpec, _ ins: LaqtaInstruction, _ req: AVAsynchronousVideoCompositionRequest,
                       _ frame: CGRect, _ t: Double) -> CIImage? {
        guard let pb = req.sourceFrame(byTrackID: l.trackID) else { return nil }
        let raw = CIImage(cvPixelBuffer: pb)
        var tr = l.transform
        if !l.trackX.isEmpty, l.contentSize.width > 0 {
            // إبقاء الوجه في منتصف الإطار دون كشف حواف فارغة
            let st = l.srcStart + (t - l.start) * l.speed
            var fx = SmartFrame.value(l.trackX, step: l.trackStep, at: st)
            let fy = SmartFrame.value(l.trackY, step: l.trackStep, at: st)
            if l.flip { fx = 1 - fx }
            let W = l.contentSize.width, H = l.contentSize.height
            let mx = max(0, (W - frame.width) / 2), my = max(0, (H - frame.height) / 2)
            let dx = max(-mx, min(mx, (0.5 - CGFloat(fx)) * W))
            let dy = max(-my, min(my, (CGFloat(fy) - 0.5) * H))
            tr = tr.concatenating(CGAffineTransform(translationX: dx, y: dy))
        }
        if l.kenBurns, l.end > l.start {
            let p = max(0, min(1, (t - l.start) / (l.end - l.start)))
            let s = 1 + 0.15 * p
            tr = tr.concatenating(CGAffineTransform(translationX: -frame.midX, y: -frame.midY))
                .concatenating(CGAffineTransform(scaleX: s, y: s))
                .concatenating(CGAffineTransform(translationX: frame.midX, y: frame.midY))
        }
        var main = Effects.color(raw.transformed(by: tr).cropped(to: frame), l.color).cropped(to: frame)
        if l.bokeh > 0.01, let mask = personMask(pb) {
            // تصوير سينمائي: الأشخاص واضحون والخلفية ضبابية
            let sx = raw.extent.width / mask.extent.width, sy = raw.extent.height / mask.extent.height
            let m = mask.transformed(by: CGAffineTransform(scaleX: sx, y: sy)).transformed(by: tr)
                .clampedToExtent().applyingGaussianBlur(sigma: 3).cropped(to: frame)
            let blurred = main.clampedToExtent().applyingGaussianBlur(sigma: 3 + 25 * l.bokeh).cropped(to: frame)
            main = main.applyingFilter("CIBlendWithMask", parameters: [
                kCIInputBackgroundImageKey: blurred, kCIInputMaskImageKey: m,
            ]).cropped(to: frame)
        }
        let bg: CIImage
        switch ins.background {
        case .black: bg = CIImage(color: .black).cropped(to: frame)
        case .color: bg = CIImage(color: ins.bgColor).cropped(to: frame)
        case .blur:
            let fillImg = Effects.color(raw.transformed(by: l.bgTransform).cropped(to: frame), l.color)
            bg = fillImg.clampedToExtent().applyingGaussianBlur(sigma: 40)
                .applyingFilter("CIColorControls", parameters: [kCIInputBrightnessKey: -0.08])
                .cropped(to: frame)
        }
        return main.composited(over: bg)
    }
}

/// تأثيرات الصورة المشتركة (تُستخدم أيضاً لمعاينة الفلاتر في نافذة الألوان)
enum Effects {
    static func color(_ input: CIImage, _ c: ColorAdjust) -> CIImage {
        guard !c.isIdentity else { return input }
        var img = input
        if c.denoise > 0 {
            img = img.applyingFilter("CINoiseReduction", parameters: [
                "inputNoiseLevel": 0.01 + 0.05 * c.denoise, kCIInputSharpnessKey: 0.4,
            ])
        }
        if c.sharpen > 0 {
            img = img.applyingFilter("CISharpenLuminance", parameters: [
                kCIInputSharpnessKey: 0.2 + 1.2 * c.sharpen, kCIInputRadiusKey: 1.5,
            ])
        }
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

    /// نص أو ملصق في لحظة معينة مع حركة الظهور والاختفاء
    static func overlay(_ o: OverlaySpec, t: Double, frameHeight: CGFloat) -> CIImage {
        var ov = CIImage(cgImage: o.image)
        let w = ov.extent.width, h = ov.extent.height
        let f = min(0.4, (o.end - o.start) / 4)
        let pin = f > 0 ? max(0, min(1, (t - o.start) / f)) : 1
        let pout = f > 0 ? max(0, min(1, (o.end - t) / f)) : 1
        let p = smooth(min(pin, pout))
        var alpha = o.opacity
        var scale = 1.0
        var dy = 0.0
        switch o.anim {
        case .none: break
        case .fade: alpha *= p
        case .slideUp: alpha *= p; dy = -(1 - p) * Double(h) * 0.6
        case .zoom: alpha *= p; scale = 0.6 + 0.4 * p
        }
        let cx = o.center.x, cy = frameHeight - o.center.y + CGFloat(dy)
        ov = ov.transformed(by: CGAffineTransform(translationX: -w / 2, y: -h / 2)
            .concatenating(CGAffineTransform(scaleX: scale, y: scale))
            .concatenating(CGAffineTransform(translationX: cx, y: cy)))
        if alpha < 0.999 { ov = withAlpha(ov, alpha) }
        return ov
    }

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
