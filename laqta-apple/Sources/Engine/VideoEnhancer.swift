import AVFoundation
import VideoToolbox

/// رفع دقة الفيديو بالذكاء الاصطناعي المدمج في أبل (يحتاج نظام 26 أو أحدث)
enum VideoEnhancer {
    static var isSupported: Bool {
        #if compiler(>=6.2) && !targetEnvironment(simulator)
        if #available(iOS 26, macOS 26, *) { return VTSuperResolutionScalerConfiguration.isSupported }
        #endif
        return false
    }

    static func upscale(_ src: URL, progress: @escaping (Double) -> Void) async throws -> URL {
        #if compiler(>=6.2) && !targetEnvironment(simulator)
        if #available(iOS 26, macOS 26, *) { return try await SuperRes.run(src, progress) }
        #endif
        throw NSError(domain: "laqta", code: 50, userInfo: [NSLocalizedDescriptionKey: "رفع الدقة يحتاج نظام 26 أو أحدث"])
    }
}

#if compiler(>=6.2) && !targetEnvironment(simulator)
@available(iOS 26, macOS 26, *)
private enum SuperRes {
    static func fail(_ s: String) -> NSError { NSError(domain: "laqta", code: 51, userInfo: [NSLocalizedDescriptionKey: s]) }

    static func run(_ src: URL, _ progress: @escaping (Double) -> Void) async throws -> URL {
        let asset = AVURLAsset(url: src)
        guard let vt = try await asset.loadTracks(withMediaType: .video).first else { throw fail("لا يوجد فيديو") }
        let (natural, pref, range, fps) = try await vt.load(.naturalSize, .preferredTransform, .timeRange, .nominalFrameRate)
        let w = Int(natural.width), h = Int(natural.height)
        let factors = VTSuperResolutionScalerConfiguration.supportedScaleFactors.sorted()
        guard let factor = factors.last(where: { max(w, h) * $0 <= 3840 }) else {
            throw fail("دقة المقطع عالية أصلاً، لا يحتاج رفعاً")
        }
        guard let config = VTSuperResolutionScalerConfiguration(
            frameWidth: w, frameHeight: h, scaleFactor: factor, inputType: .video,
            usePrecomputedFlow: false, qualityPrioritization: .normal,
            revision: VTSuperResolutionScalerConfiguration.defaultRevision) else { throw fail("الجهاز لا يدعم رفع الدقة") }
        if config.configurationModelStatus != .ready {
            Diag.shared.log("تنزيل نموذج رفع الدقة")
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
                config.downloadConfigurationModel { err in
                    if let err { c.resume(throwing: err) } else { c.resume() }
                }
            }
        }
        let processor = VTFrameProcessor()
        try processor.startSession(configuration: config)
        defer { processor.endSession() }

        let reader = try AVAssetReader(asset: asset)
        let vOut = AVAssetReaderTrackOutput(track: vt, outputSettings: config.sourcePixelBufferAttributes as [String: Any])
        vOut.alwaysCopiesSampleData = false
        reader.add(vOut)

        let out = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mov")
        let writer = try AVAssetWriter(outputURL: out, fileType: .mov)
        let ow = w * factor, oh = h * factor
        let bitrate = Int(Double(ow * oh) * Double(max(24, fps)) * 0.12)
        let vIn = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.hevc,
            AVVideoWidthKey: ow,
            AVVideoHeightKey: oh,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: bitrate],
        ])
        vIn.transform = pref
        vIn.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: vIn, sourcePixelBufferAttributes: nil)
        writer.add(vIn)

        // الصوت يُنسخ كما هو بقارئ مستقل
        var aReader: AVAssetReader?
        var aOut: AVAssetReaderTrackOutput?
        var aIn: AVAssetWriterInput?
        if let at = try await asset.loadTracks(withMediaType: .audio).first {
            let r = try AVAssetReader(asset: asset)
            let o = AVAssetReaderTrackOutput(track: at, outputSettings: nil)
            r.add(o)
            let hint = try await at.load(.formatDescriptions).first
            let i = AVAssetWriterInput(mediaType: .audio, outputSettings: nil, sourceFormatHint: hint)
            i.expectsMediaDataInRealTime = false
            writer.add(i)
            aReader = r; aOut = o; aIn = i
        }

        guard reader.startReading(), writer.startWriting() else { throw reader.error ?? writer.error ?? fail("تعذر البدء") }
        writer.startSession(atSourceTime: range.start)

        var pool: CVPixelBufferPool?
        CVPixelBufferPoolCreate(nil, nil, config.destinationPixelBufferAttributes as CFDictionary, &pool)
        guard let pool else { throw fail("تعذر تجهيز الذاكرة") }

        var prevSrc: VTFrameProcessorFrame?
        var prevOut: VTFrameProcessorFrame?
        let total = max(0.1, range.duration.seconds)
        while let sb = vOut.copyNextSampleBuffer() {
            try Task.checkCancellation()
            guard let pb = CMSampleBufferGetImageBuffer(sb) else { continue }
            let pts = CMSampleBufferGetPresentationTimeStamp(sb)
            var dstOut: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &dstOut)
            guard let dst = dstOut,
                  let sf = VTFrameProcessorFrame(buffer: pb, presentationTimeStamp: pts),
                  let df = VTFrameProcessorFrame(buffer: dst, presentationTimeStamp: pts),
                  let params = VTSuperResolutionScalerParameters(sourceFrame: sf, previousFrame: prevSrc,
                                                                 previousOutputFrame: prevOut, opticalFlow: nil,
                                                                 submissionMode: .sequential, destinationFrame: df)
            else { continue }
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
                processor.process(parameters: params) { _, err in
                    if let err { c.resume(throwing: err) } else { c.resume() }
                }
            }
            prevSrc = sf
            prevOut = df
            while !vIn.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 2_000_000) }
            adaptor.append(dst, withPresentationTime: pts)
            progress(min(0.97, (pts - range.start).seconds / total))
        }
        vIn.markAsFinished()
        if let aReader, let aOut, let aIn, aReader.startReading() {
            while let s = aOut.copyNextSampleBuffer() {
                while !aIn.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 2_000_000) }
                aIn.append(s)
            }
            aIn.markAsFinished()
        }
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? fail("فشل حفظ المقطع المحسّن") }
        Diag.shared.log("رفع الدقة ×\(factor): \(w)×\(h) → \(ow)×\(oh)")
        progress(1)
        return out
    }
}
#endif
