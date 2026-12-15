import AVFoundation
import Foundation
import VideoToolbox

/// مستوى الضغط: كمية البيانات لكل بكسل بترميز «إتش إي في سي» الأكفأ
enum CompressLevel: String, CaseIterable, Identifiable, Sendable {
    case same, balanced, small
    var id: String { rawValue }
    var title: String {
        switch self {
        case .same: return "بدون فرق ملحوظ"
        case .balanced: return "متوازن"
        case .small: return "أصغر حجم"
        }
    }
    var bitsPerPixel: Double {
        switch self {
        case .same: return 0.10
        case .balanced: return 0.07
        case .small: return 0.045
        }
    }
}

struct CompressResult: Sendable {
    let url: URL?          // لا يوجد ملف إذا لم يكن الضغط مفيداً
    let before: Int64
    let after: Int64
}

/// يصغّر حجم الفيديو بنفس الدقة وعدد الإطارات والصوت والاتجاه والبيانات (التاريخ والموقع)،
/// ويحافظ على ألوان الفيديو عالي المدى (إتش دي آر) بعمق 10 بت
enum VideoCompressor {

    final class Flag: @unchecked Sendable { var cancelled = false }

    static func fileSize(_ url: URL) -> Int64 {
        (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int64) ?? 0
    }

    static func compress(_ src: URL, level: CompressLevel, flag: Flag,
                         progress: @escaping @Sendable (Double) -> Void) async throws -> CompressResult {
        let before = fileSize(src)
        let asset = AVURLAsset(url: src, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        guard let vt = try await asset.loadTracks(withMediaType: .video).first else { throw err("الملف ليس فيه فيديو") }
        let (natural, pref, fpsRaw, dataRate, descs) = try await vt.load(.naturalSize, .preferredTransform, .nominalFrameRate,
                                                                          .estimatedDataRate, .formatDescriptions)
        let duration = try await asset.load(.duration).seconds
        let fps = Double(fpsRaw > 1 ? min(fpsRaw, 120) : 30)
        let w = abs(natural.width), h = abs(natural.height)

        // ألوان المصدر (للحفاظ على الإتش دي آر)
        var hdr = false
        var colors: [String: Any] = [
            AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
            AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
            AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
        ]
        if let d = descs.first {
            let ext = { (k: CFString) -> String? in CMFormatDescriptionGetExtension(d, extensionKey: k) as? String }
            if let p = ext(kCMFormatDescriptionExtension_ColorPrimaries) { colors[AVVideoColorPrimariesKey] = p }
            if let t = ext(kCMFormatDescriptionExtension_TransferFunction) {
                colors[AVVideoTransferFunctionKey] = t
                hdr = t == (kCMFormatDescriptionTransferFunction_ITU_R_2100_HLG as String)
                    || t == (kCMFormatDescriptionTransferFunction_SMPTE_ST_2084_PQ as String)
            }
            if let mtx = ext(kCMFormatDescriptionExtension_YCbCrMatrix) { colors[AVVideoYCbCrMatrixKey] = mtx }
        }

        // معدل البيانات المستهدف، ولا نضغط إذا لن يصغر الحجم فعلاً
        var target = Double(w * h) * fps * level.bitsPerPixel * (hdr ? 1.25 : 1)
        if dataRate > 0 {
            if target > Double(dataRate) * 0.8 { return CompressResult(url: nil, before: before, after: before) }
            target = min(target, Double(dataRate) * 0.75)
        }
        target = max(target, 400_000)

        let out = FileManager.default.temporaryDirectory.appendingPathComponent("compressed-\(UUID().uuidString).mov")
        let reader = try AVAssetReader(asset: asset)
        let writer = try AVAssetWriter(outputURL: out, fileType: .mov)
        writer.metadata = (try? await asset.load(.metadata)) ?? []
        writer.shouldOptimizeForNetworkUse = true

        let vOut = AVAssetReaderTrackOutput(track: vt, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: hdr ? kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange
                                                             : kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
        ])
        vOut.alwaysCopiesSampleData = false
        guard reader.canAdd(vOut) else { throw err("تعذّر قراءة الفيديو") }
        reader.add(vOut)

        let vIn = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.hevc,
            AVVideoWidthKey: w,
            AVVideoHeightKey: h,
            AVVideoColorPropertiesKey: colors,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: Int(target),
                AVVideoExpectedSourceFrameRateKey: Int(fps.rounded()),
                AVVideoMaxKeyFrameIntervalDurationKey: 2,
                AVVideoProfileLevelKey: hdr ? (kVTProfileLevel_HEVC_Main10_AutoLevel as String)
                                            : (kVTProfileLevel_HEVC_Main_AutoLevel as String),
            ] as [String: Any],
        ])
        vIn.transform = pref
        vIn.expectsMediaDataInRealTime = false
        guard writer.canAdd(vIn) else { throw err("الجهاز لا يدعم هذا الترميز") }
        writer.add(vIn)

        // الصوت: كما هو إن كان «إيه إيه سي»، وإلا يُرمَّز بجودة عالية
        var aOut: AVAssetReaderTrackOutput?
        var aIn: AVAssetWriterInput?
        if let at = try await asset.loadTracks(withMediaType: .audio).first {
            let ad = try await at.load(.formatDescriptions).first
            let isAAC = ad.map { CMFormatDescriptionGetMediaSubType($0) == kAudioFormatMPEG4AAC } ?? false
            let o = AVAssetReaderTrackOutput(track: at, outputSettings: isAAC ? nil : [AVFormatIDKey: kAudioFormatLinearPCM])
            let i = AVAssetWriterInput(mediaType: .audio,
                                       outputSettings: isAAC ? nil : [AVFormatIDKey: kAudioFormatMPEG4AAC, AVNumberOfChannelsKey: 2,
                                                                      AVSampleRateKey: 48000, AVEncoderBitRateKey: 192_000],
                                       sourceFormatHint: isAAC ? ad : nil)
            i.expectsMediaDataInRealTime = false
            if reader.canAdd(o), writer.canAdd(i) { reader.add(o); writer.add(i); aOut = o; aIn = i }
        }

        guard writer.startWriting() else { throw writer.error ?? err("تعذّر بدء الكتابة") }
        guard reader.startReading() else { throw reader.error ?? err("تعذّر قراءة الملف") }
        writer.startSession(atSourceTime: .zero)

        await withTaskGroup(of: Void.self) { g in
            g.addTask {
                await pump(vOut, vIn, queue: "laqta.compress.v", flag: flag, reader: reader) { t in
                    if duration > 0 { progress(min(0.99, t / duration)) }
                }
            }
            if let aOut, let aIn {
                g.addTask { await pump(aOut, aIn, queue: "laqta.compress.a", flag: flag, reader: reader) { _ in } }
            }
        }

        if flag.cancelled || reader.status == .failed {
            writer.cancelWriting()
            try? FileManager.default.removeItem(at: out)
            if flag.cancelled { throw CancellationError() }
            throw reader.error ?? err("تعذّر قراءة الملف")
        }
        await writer.finishWriting()
        guard writer.status == .completed else {
            try? FileManager.default.removeItem(at: out)
            throw writer.error ?? err("تعذّر إنهاء الملف")
        }
        let after = fileSize(out)
        progress(1)
        if after <= 0 || after >= Int64(Double(before) * 0.95) {
            try? FileManager.default.removeItem(at: out)
            return CompressResult(url: nil, before: before, after: before)
        }
        return CompressResult(url: out, before: before, after: after)
    }

    private static func pump(_ output: AVAssetReaderTrackOutput, _ input: AVAssetWriterInput, queue: String, flag: Flag,
                             reader: AVAssetReader, onTime: @escaping (Double) -> Void) async {
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            var finished = false
            input.requestMediaDataWhenReady(on: DispatchQueue(label: queue)) {
                while input.isReadyForMoreMediaData && !finished {
                    if flag.cancelled { reader.cancelReading() }
                    if let sb = output.copyNextSampleBuffer() {
                        onTime(CMSampleBufferGetPresentationTimeStamp(sb).seconds)
                        if !input.append(sb) { finished = true }
                    } else {
                        finished = true
                    }
                    if finished {
                        input.markAsFinished()
                        cont.resume()
                        return
                    }
                }
            }
        }
    }

    private static func err(_ m: String) -> NSError {
        NSError(domain: "laqta", code: 80, userInfo: [NSLocalizedDescriptionKey: m])
    }
}
