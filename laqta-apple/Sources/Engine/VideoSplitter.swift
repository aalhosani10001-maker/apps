import AVFoundation

/// تقسيم فيديو إلى أجزاء متتالية، كل جزء لا يتجاوز حجماً محدداً، بدون إعادة ترميز (نفس الجودة تماماً)
enum VideoSplitter {
    final class Flag: @unchecked Sendable { var cancelled = false }

    /// الحجم بالميجابايت كما يعرضه جهاز أبل (1 ميجا = 1,000,000 بايت) مع هامش أمان 2%
    static func bytes(forMB mb: Double) -> Int64 { Int64(mb * 1_000_000 * 0.98) }

    /// يرجع روابط الأجزاء بالترتيب داخل مجلد outDir
    static func split(_ src: URL, maxBytes: Int64, outDir: URL, baseName: String, flag: Flag,
                      progress: @escaping @Sendable (Double) -> Void) async throws -> [URL] {
        let asset = AVURLAsset(url: src)
        let total = try await asset.load(.duration)
        let totalSec = total.seconds
        guard totalSec > 0 else { throw err("الفيديو فارغ أو لا يمكن قراءته") }
        let size = VideoCompressor.fileSize(src)
        guard maxBytes >= 100_000 else { throw err("الحجم المختار صغير جداً") }
        if size <= maxBytes { throw err("الفيديو أصغر من الحجم المختار، لا يحتاج تقسيم") }

        let ext = src.pathExtension.lowercased() == "mp4" ? "mp4" : "mov"
        let type: AVFileType = ext == "mp4" ? .mp4 : .mov
        try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
        let rate = Double(size) / totalSec               // بايت في الثانية تقريباً
        let count = Int(ceil(Double(size) / Double(maxBytes)))
        let digits = count >= 100 ? 3 : 2

        var parts: [URL] = []
        var start = CMTime.zero
        var guess = Double(maxBytes) / rate * 0.97        // مدة تقريبية لكل جزء
        while CMTimeCompare(start, total) < 0 {
            if flag.cancelled { throw CancellationError() }
            let n = parts.count + 1
            let dst = outDir.appendingPathComponent("\(baseName)-جزء-\(String(format: "%0\(digits)d", n)).\(ext)")
            try? FileManager.default.removeItem(at: dst)
            // مدة تقديرية حسب معدل البيانات، ثم تصحيح حسب الحجم الفعلي حتى يقترب من الحد بدون تجاوزه
            let remain = CMTimeSubtract(total, start).seconds
            var len = min(guess, remain)
            var ok = false
            for attempt in 0..<8 {
                try await export(asset, range: CMTimeRange(start: start, duration: CMTime(seconds: len, preferredTimescale: 600)),
                                 to: dst, type: type, flag: flag)
                let got = max(1, VideoCompressor.fileSize(dst))
                Diag.shared.log(String(format: "تقسيم: محاولة %d للجزء %d مدة %.2f ث ← %lld بايت", attempt + 1, n, len, got))
                if got <= maxBytes {
                    // مقبول: آخر جزء، أو قريب من الحد، أو انتهت المحاولات
                    if len >= remain - 0.01 || Double(got) >= Double(maxBytes) * 0.85 || attempt >= 5 { ok = true; break }
                    len = min(remain, len * Double(maxBytes) / Double(got) * 0.96)
                } else {
                    len = max(0.3, len * Double(maxBytes) / Double(got) * 0.94)
                }
                try? FileManager.default.removeItem(at: dst)
            }
            guard ok else { throw err("تعذّر إخراج الجزء \(n) ضمن الحجم المختار") }
            let d = try await AVURLAsset(url: dst).load(.duration)
            guard d.seconds > 0.2 else { try? FileManager.default.removeItem(at: dst); throw err("الحجم المختار أصغر من أن يحمل لقطة واحدة") }
            parts.append(dst)
            Diag.shared.log(String(format: "تقسيم: جزء %d من %.2f ث مدته %.2f ث وحجمه %lld بايت (الحد %lld)", n, start.seconds, d.seconds, VideoCompressor.fileSize(dst), maxBytes))
            guess = d.seconds
            start = CMTimeAdd(start, d)
            // الباقي قصير جداً (أقل من ربع ثانية): نتوقف
            if CMTimeSubtract(total, start).seconds < 0.25 { break }
            progress(min(1, start.seconds / totalSec))
        }
        progress(1)
        return parts
    }

    private static func export(_ asset: AVAsset, range: CMTimeRange, to url: URL, type: AVFileType,
                               flag: Flag) async throws {
        guard let s = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetPassthrough) else {
            throw err("لا يمكن تقسيم هذا النوع من الفيديو")
        }
        s.outputURL = url
        s.outputFileType = s.supportedFileTypes.contains(type) ? type : (s.supportedFileTypes.first ?? .mov)
        s.timeRange = range
        s.shouldOptimizeForNetworkUse = true
        let box = SessionBox(s)
        await withTaskCancellationHandler {
            await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
                box.session.exportAsynchronously { c.resume() }
                // متابعة الإيقاف
                Task.detached {
                    while box.session.status == .exporting || box.session.status == .waiting {
                        if flag.cancelled { box.session.cancelExport(); break }
                        try? await Task.sleep(nanoseconds: 200_000_000)
                    }
                }
            }
        } onCancel: { box.session.cancelExport() }
        if flag.cancelled { throw CancellationError() }
        if s.status != .completed {
            let e = s.error as NSError?
            let u = e?.userInfo[NSUnderlyingErrorKey] as? NSError
            Diag.shared.log("تقسيم: فشل الإخراج \(e?.domain ?? "") \(e?.code ?? 0) \(u?.domain ?? "") \(u?.code ?? 0) \(e?.localizedFailureReason ?? "")")
            throw s.error ?? err("فشل إخراج الجزء")
        }
    }

    private final class SessionBox: @unchecked Sendable {
        let session: AVAssetExportSession
        init(_ s: AVAssetExportSession) { session = s }
    }

    private static func err(_ m: String) -> NSError { NSError(domain: "laqta", code: 91, userInfo: [NSLocalizedDescriptionKey: m]) }
}
