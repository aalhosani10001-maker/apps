import AVFoundation
import Vision

/// تتبع الوجه: يحلل المقطع ويحفظ مكان الوجه كل ربع ثانية تقريباً، ليبقى في منتصف الإطار عند التحويل من أفقي إلى عمودي
enum SmartFrame {
    static func analyze(_ url: URL, duration: Double, progress: @escaping (Double) -> Void) async throws -> (x: [Double], y: [Double], step: Double) {
        let step = max(0.25, duration / 1200)
        let n = max(1, Int(ceil(duration / step)))
        let gen = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        gen.appliesPreferredTrackTransform = true
        gen.maximumSize = CGSize(width: 480, height: 480)
        gen.requestedTimeToleranceBefore = CMTime(seconds: step / 2, preferredTimescale: 600)
        gen.requestedTimeToleranceAfter = CMTime(seconds: step / 2, preferredTimescale: 600)

        var xs = [Double](repeating: .nan, count: n)
        var ys = [Double](repeating: .nan, count: n)
        for i in 0..<n {
            try Task.checkCancellation()
            let t = CMTime(seconds: min(duration - 0.01, Double(i) * step), preferredTimescale: 600)
            guard let img = try? await gen.image(at: t).image else { continue }
            if let p = subjectCenter(img) { xs[i] = p.x; ys[i] = p.y }
            if i % 8 == 0 { progress(Double(i) / Double(n)) }
        }
        let fx = smooth(fill(xs)), fy = smooth(fill(ys))
        let found = xs.filter { !$0.isNaN }.count
        Diag.shared.log("تتبع الوجه: \(found)/\(n) نقاط")
        if found == 0 {
            throw NSError(domain: "laqta", code: 60, userInfo: [NSLocalizedDescriptionKey: "لم يُعثر على وجه أو شخص في المقطع"])
        }
        progress(1)
        return (fx, fy, step)
    }

    /// مركز أكبر وجه (أو أكبر شخص) بإحداثيات من ٠ إلى ١، الأصل أعلى اليسار
    private static func subjectCenter(_ img: CGImage) -> CGPoint? {
        let faces = VNDetectFaceRectanglesRequest()
        let humans = VNDetectHumanRectanglesRequest()
        let h = VNImageRequestHandler(cgImage: img, options: [:])
        try? h.perform([faces, humans])
        if let f = (faces.results ?? []).max(by: { $0.boundingBox.width < $1.boundingBox.width }) {
            let b = f.boundingBox
            // نرفع النقطة قليلاً فوق مركز الوجه لتكوين أجمل
            return CGPoint(x: b.midX, y: 1 - b.midY)
        }
        if let p = (humans.results ?? []).max(by: { $0.boundingBox.height < $1.boundingBox.height }) {
            let b = p.boundingBox
            return CGPoint(x: b.midX, y: 1 - (b.minY + b.height * 0.8))
        }
        return nil
    }

    private static func fill(_ v: [Double]) -> [Double] {
        var out = v
        var last = v.first(where: { !$0.isNaN }) ?? 0.5
        for i in out.indices { if out[i].isNaN { out[i] = last } else { last = out[i] } }
        return out
    }

    /// تنعيم بالاتجاهين حتى تتحرك الكاميرا الافتراضية بهدوء
    private static func smooth(_ v: [Double]) -> [Double] {
        guard v.count > 2 else { return v }
        let a = 0.25
        var f = v
        for i in 1..<f.count { f[i] = f[i - 1] + a * (f[i] - f[i - 1]) }
        for i in stride(from: f.count - 2, through: 0, by: -1) { f[i] = f[i + 1] + a * (f[i] - f[i + 1]) }
        return f
    }

    /// قيمة التتبع في لحظة معينة من الملف
    static func value(_ arr: [Double], step: Double, at t: Double) -> Double {
        guard !arr.isEmpty else { return 0.5 }
        let p = max(0, t / step)
        let i = min(arr.count - 1, Int(p))
        let j = min(arr.count - 1, i + 1)
        let f = p - Double(i)
        return arr[i] + (arr[j] - arr[i]) * min(1, f)
    }
}
