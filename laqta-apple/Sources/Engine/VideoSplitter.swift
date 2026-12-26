import AVFoundation

/// تقسيم فيديو إلى أجزاء متتالية، كل جزء لا يتجاوز حجماً محدداً، بدون إعادة ترميز (نفس الجودة تماماً)
enum VideoSplitter {
    final class Flag: @unchecked Sendable { var cancelled = false }

    /// الحجم بالميجابايت كما يعرضه جهاز أبل (1 ميجا = 1,000,000 بايت) مع هامش أمان 2%
    static func bytes(forMB mb: Double) -> Int64 { Int64(mb * 1_000_000 * 0.98) }

    /// تقسيم حسب الوقت: كل جزء لا يزيد عن المدة المختارة (القص عند إطار مفتاحي، بدون إعادة ترميز)
    static func splitByTime(_ src: URL, seconds: Double, outDir: URL, baseName: String, flag: Flag,
                            progress: @escaping @Sendable (Double) -> Void) async throws -> [URL] {
        let asset = AVURLAsset(url: src)
        let total = try await asset.load(.duration)
        let totalSec = total.seconds
        guard totalSec > 0 else { throw err("الفيديو فارغ أو لا يمكن قراءته") }
        guard seconds >= 1 else { throw err("المدة المختارة قصيرة جداً") }
        if totalSec <= seconds + 0.05 { throw err("الفيديو أقصر من المدة المختارة، لا يحتاج تقسيم") }
        let ext = src.pathExtension.lowercased() == "mp4" ? "mp4" : "mov"
        let type: AVFileType = ext == "mp4" ? .mp4 : .mov
        try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
        let count = Int(ceil(totalSec / seconds))
        let digits = count >= 100 ? 3 : 2
        // نقاط القص: إطارات مفتاحية (بدون تكرار بين الأجزاء)، وإن لم تتوفر فالوقت نفسه
        var cuts: [CMTime] = [.zero]
        if let keys = try? await keyframes(asset), keys.count > 2 {
            let times = keys.map(\.time)          // آخرها نهاية الفيديو
            var i = 0
            while i < times.count - 1 {
                let start = times[i].seconds
                if totalSec - start <= seconds + 0.05 { break }
                var j = i + 1
                while j < times.count - 1 && times[j + 1].seconds - start <= seconds + 0.05 { j += 1 }
                cuts.append(times[j]); i = j
            }
        } else {
            var t = seconds
            while t < totalSec - 0.25 { cuts.append(CMTime(seconds: t, preferredTimescale: 600)); t += seconds }
        }
        cuts.append(total)
        var parts: [URL] = []
        for k in 0..<(cuts.count - 1) {
            if flag.cancelled { throw CancellationError() }
            let dst = outDir.appendingPathComponent("\(baseName)-جزء-\(String(format: "%0\(digits)d", k + 1)).\(ext)")
            try? FileManager.default.removeItem(at: dst)
            let range = CMTimeRange(start: cuts[k], end: cuts[k + 1])
            try await export(asset, range: range, to: dst, type: type, flag: flag)
            Diag.shared.log(String(format: "تقسيم بالوقت: جزء %d من %.2f إلى %.2f ث (الحد %.0f ث)", k + 1, cuts[k].seconds, cuts[k + 1].seconds, seconds))
            parts.append(dst)
            progress(min(1, cuts[k + 1].seconds / totalSec))
        }
        return parts
    }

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

        // الطريقة الدقيقة: القص عند الإطارات المفتاحية فقط، فلا تتكرر بيانات بين الأجزاء ويُحسب الحجم مسبقاً
        if let keys = try? await keyframes(asset), keys.count > 1 {
            let overhead = max(0, (Double(size) - Double(keys.last!.bytes)) / totalSec)   // صوت وغيره بالثانية
            func bytesAt(_ i: Int) -> Double { Double(keys[i].bytes) + overhead * keys[i].time.seconds }
            let endBytes = Double(size)
            var parts: [URL] = []
            var i = 0
            while i < keys.count {
                if flag.cancelled { throw CancellationError() }
                let n = parts.count + 1
                let dst = outDir.appendingPathComponent("\(baseName)-جزء-\(String(format: "%0\(digits)d", n)).\(ext)")
                // أبعد إطار مفتاحي يبقى الجزء قبله تحت الحد
                let budget = Double(maxBytes) * 0.97
                var j = i + 1
                while j < keys.count && bytesAt(j) - bytesAt(i) <= budget { j += 1 }
                var toEnd = j >= keys.count && endBytes - bytesAt(i) <= budget
                if !toEnd { j = max(i + 1, j - 1) }
                var ok = false
                for _ in 0..<6 {
                    let endT = toEnd || j >= keys.count ? total : keys[j].time
                    let range = CMTimeRange(start: keys[i].time, end: endT)
                    try? FileManager.default.removeItem(at: dst)
                    try await export(asset, range: range, to: dst, type: type, flag: flag)
                    let got = VideoCompressor.fileSize(dst)
                    Diag.shared.log(String(format: "تقسيم: جزء %d من %.2f إلى %.2f ث ← %lld بايت (الحد %lld)", n, keys[i].time.seconds, endT.seconds, got, maxBytes))
                    if got <= maxBytes { ok = true; break }
                    // أكبر من الحد: نرجع إطاراً مفتاحياً واحداً
                    if toEnd { toEnd = false; j = keys.count - 1 } else { j -= 1 }
                    if j <= i { break }
                }
                guard ok else {
                    try? FileManager.default.removeItem(at: dst)
                    throw err("الحجم المختار أصغر من أصغر مقطع يمكن قصه بدون إعادة ترميز في هذا الفيديو. اختر حجماً أكبر.")
                }
                parts.append(dst)
                if toEnd || j >= keys.count - 1 { break }
                i = j
                progress(min(1, keys[i].time.seconds / totalSec))
            }
            progress(1)
            return parts
        }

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
            guard ok else { try? FileManager.default.removeItem(at: dst); throw err("الحجم المختار أصغر من أصغر مقطع يمكن قصه بدون إعادة ترميز في هذا الفيديو. اختر حجماً أكبر.") }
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

    struct Key { let time: CMTime; let bytes: Int64 }   // bytes = حجم الفيديو قبل هذا الإطار

    /// قائمة الإطارات المفتاحية مع الحجم التراكمي لبيانات الفيديو قبل كل منها
    static func keyframes(_ asset: AVAsset) async throws -> [Key]? {
        guard let v = try await asset.loadTracks(withMediaType: .video).first else { return nil }
        // قراءة الفيديو بدون فك ترميز: نعرف كل إطار مفتاحي وحجم بياناته
        let reader = try AVAssetReader(asset: asset)
        let out = AVAssetReaderTrackOutput(track: v, outputSettings: nil)
        out.alwaysCopiesSampleData = false
        guard reader.canAdd(out) else { return nil }
        reader.add(out)
        guard reader.startReading() else { return nil }
        var keys: [Key] = []
        var cum: Int64 = 0
        while let sb = out.copyNextSampleBuffer() {
            let n = CMSampleBufferGetNumSamples(sb)
            guard n > 0 else { continue }
            var sync = true
            if let arr = CMSampleBufferGetSampleAttachmentsArray(sb, createIfNecessary: false) as? [[CFString: Any]],
               let first = arr.first, let ns = first[kCMSampleAttachmentKey_NotSync] as? Bool, ns { sync = false }
            if sync { keys.append(Key(time: CMSampleBufferGetPresentationTimeStamp(sb), bytes: cum)) }
            cum += Int64(CMSampleBufferGetTotalSampleSize(sb))
        }
        guard reader.status == .completed else { return nil }
        keys.sort { CMTimeCompare($0.time, $1.time) < 0 }
        // الجزء الأول يبدأ من الصفر حتى لا يضيع أول جزء من الثانية
        if !keys.isEmpty { keys[0] = Key(time: .zero, bytes: 0) }
        keys.append(Key(time: try await asset.load(.duration), bytes: cum))   // النهاية
        Diag.shared.log("تقسيم: \(keys.count - 1) إطار مفتاحي، فيديو \(cum) بايت")
        return keys.count > 2 ? keys : nil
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
