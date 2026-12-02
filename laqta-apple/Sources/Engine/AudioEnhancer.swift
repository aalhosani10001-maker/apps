import AVFoundation
import AudioToolbox

/// تحسين الصوت على الجهاز: عزل الكلام عن الضجيج (نفس وحدة النظام في برامج أبل) + إزالة الطنين المنخفض + رفع المستوى.
enum AudioEnhancer {

    static var isolationAvailable: Bool {
        var d = isolationDesc
        return AudioComponentFindNext(nil, &d) != nil
    }

    private static var isolationDesc: AudioComponentDescription {
        AudioComponentDescription(componentType: kAudioUnitType_Effect,
                                  componentSubType: kAudioUnitSubType_AUSoundIsolation,
                                  componentManufacturer: kAudioUnitManufacturer_Apple,
                                  componentFlags: 0, componentFlagsMask: 0)
    }

    /// يأخذ ملف فيديو أو صوت ويُرجع ملف صوت محسّن بنفس التوقيت
    static func enhance(_ src: URL, progress: @escaping (Double) -> Void) async throws -> URL {
        let tmp = FileManager.default.temporaryDirectory
        // ١) استخراج الصوت إلى ملف صوتي عادي
        let extracted = tmp.appendingPathComponent(UUID().uuidString + ".m4a")
        let asset = AVURLAsset(url: src)
        guard !(try await asset.loadTracks(withMediaType: .audio)).isEmpty else {
            throw NSError(domain: "laqta", code: 40, userInfo: [NSLocalizedDescriptionKey: "المقطع لا يحتوي صوتاً"])
        }
        guard let ex = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
            throw NSError(domain: "laqta", code: 41)
        }
        ex.outputURL = extracted
        ex.outputFileType = .m4a
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in ex.exportAsynchronously { @Sendable in c.resume() } }
        guard ex.status == .completed else { throw ex.error ?? NSError(domain: "laqta", code: 42) }
        defer { try? FileManager.default.removeItem(at: extracted) }

        // ٢) المعالجة دون اتصال
        let input = try AVAudioFile(forReading: extracted)
        let format = input.processingFormat
        let engine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        engine.attach(player)
        var chain: [AVAudioNode] = [player]
        if isolationAvailable {
            let iso = AVAudioUnitEffect(audioComponentDescription: isolationDesc)
            AudioUnitSetParameter(iso.audioUnit, AudioUnitParameterID(kAUSoundIsolationParam_WetDryMixPercent),
                                  kAudioUnitScope_Global, 0, 100, 0)
            engine.attach(iso)
            chain.append(iso)
        } else {
            Diag.shared.log("وحدة عزل الصوت غير متوفرة؛ تحسين بسيط فقط")
        }
        let eq = AVAudioUnitEQ(numberOfBands: 2)
        eq.bands[0].filterType = .highPass
        eq.bands[0].frequency = 80
        eq.bands[0].bypass = false
        eq.bands[1].filterType = .parametric      // وضوح الكلام
        eq.bands[1].frequency = 3000
        eq.bands[1].bandwidth = 1.2
        eq.bands[1].gain = 2.5
        eq.bands[1].bypass = false
        engine.attach(eq)
        chain.append(eq)
        for i in 0..<(chain.count - 1) { engine.connect(chain[i], to: chain[i + 1], format: format) }
        engine.connect(chain.last!, to: engine.mainMixerNode, format: format)

        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4096)
        try engine.start()
        player.scheduleFile(input, at: nil, completionHandler: nil)
        player.play()

        let raw = tmp.appendingPathComponent(UUID().uuidString + ".caf")
        let rendered = try AVAudioFile(forWriting: raw, settings: engine.manualRenderingFormat.settings)
        guard let buf = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat,
                                         frameCapacity: engine.manualRenderingMaximumFrameCount) else { throw NSError(domain: "laqta", code: 43) }
        var peak: Float = 0
        var sumSq: Double = 0
        var count: Double = 0
        let total = input.length
        while engine.manualRenderingSampleTime < total {
            let left = AVAudioFrameCount(total - engine.manualRenderingSampleTime)
            let st = try engine.renderOffline(min(buf.frameCapacity, left), to: buf)
            if st == .success {
                try rendered.write(from: buf)
                if let ch = buf.floatChannelData {
                    for c in 0..<Int(buf.format.channelCount) {
                        let p = ch[c]
                        for i in stride(from: 0, to: Int(buf.frameLength), by: 4) {
                            let v = abs(p[i]); peak = max(peak, v); sumSq += Double(v * v); count += 1
                        }
                    }
                }
                progress(Double(engine.manualRenderingSampleTime) / Double(max(1, total)) * 0.8)
            } else if st == .error {
                throw NSError(domain: "laqta", code: 44)
            }
        }
        player.stop()
        engine.stop()

        // ٣) رفع المستوى: هدف متوسط ‎-18 ديسيبل بدون تشويه
        let rms = sqrt(sumSq / max(1, count))
        var gain = rms > 0 ? Float(pow(10, -18.0 / 20.0) / rms) : 1
        if peak > 0 { gain = min(gain, 0.95 / peak) }
        gain = max(0.5, min(gain, 8))
        let reader = try AVAudioFile(forReading: raw)
        let out = tmp.appendingPathComponent(UUID().uuidString + ".m4a")
        let writer = try AVAudioFile(forWriting: out, settings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: reader.processingFormat.sampleRate,
            AVNumberOfChannelsKey: reader.processingFormat.channelCount,
            AVEncoderBitRateKey: 192_000,
        ], commonFormat: .pcmFormatFloat32, interleaved: false)
        guard let b2 = AVAudioPCMBuffer(pcmFormat: reader.processingFormat, frameCapacity: 8192) else { throw NSError(domain: "laqta", code: 45) }
        while reader.framePosition < reader.length {
            try reader.read(into: b2)
            if let ch = b2.floatChannelData {
                for c in 0..<Int(b2.format.channelCount) {
                    let p = ch[c]
                    for i in 0..<Int(b2.frameLength) { p[i] = max(-1, min(1, p[i] * gain)) }
                }
            }
            try writer.write(from: b2)
            progress(0.8 + 0.2 * Double(reader.framePosition) / Double(max(1, reader.length)))
        }
        try? FileManager.default.removeItem(at: raw)
        Diag.shared.log("تحسين الصوت: رفع \(String(format: "%.1f", gain))× عزل=\(isolationAvailable)")
        return out
    }
}
