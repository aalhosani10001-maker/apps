import AVFoundation
import Foundation
import WhisperKit

enum SpeechLanguage: String, CaseIterable, Identifiable, Sendable {
    case arabic = "ar", english = "en", auto
    var id: String { rawValue }
    var title: String {
        switch self {
        case .arabic: return "العربية"
        case .english: return "الإنجليزية"
        case .auto: return "تلقائي"
        }
    }
}

/// محرك تحويل الكلام إلى نص على الجهاز (نموذج ويسبر الكبير، يُحمَّل مرة واحدة)
actor SpeechEngine {
    static let shared = SpeechEngine()

    /// النموذج الدقيق المناسب للآيفون والماك (حوالي 626 ميجابايت)
    static var modelName: String {
        let a = ProcessInfo.processInfo.arguments
        if let i = a.firstIndex(of: "-speechModel"), i + 1 < a.count { return a[i + 1] }
        return "large-v3-v20240930_626MB"
    }
    static let approxMB = 626

    static var folder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Laqta/Models", isDirectory: true)
    }
    private static var savedKey: String { "speechModelPath-" + modelName }

    /// هل النموذج موجود على الجهاز؟
    nonisolated static var isDownloaded: Bool {
        guard let p = UserDefaults.standard.string(forKey: savedKey) else { return false }
        return FileManager.default.fileExists(atPath: p)
    }

    private var kit: WhisperKit?

    enum Stage: Sendable { case downloading(Double), loading, listening(Double) }

    private func load(_ report: @escaping @Sendable (Stage) -> Void) async throws -> WhisperKit {
        if let kit { return kit }
        try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        var path = UserDefaults.standard.string(forKey: Self.savedKey)
        if path == nil || !FileManager.default.fileExists(atPath: path!) {
            report(.downloading(0))
            let url = try await WhisperKit.download(variant: Self.modelName, downloadBase: Self.folder) { p in
                report(.downloading(p.fractionCompleted))
            }
            path = url.path
            UserDefaults.standard.set(url.path, forKey: Self.savedKey)
        }
        report(.loading)
        let cfg = WhisperKitConfig(modelFolder: path, tokenizerFolder: Self.folder, verbose: false,
                                   prewarm: true, load: true, download: false)
        let k = try await WhisperKit(cfg)
        kit = k
        return k
    }

    /// يكتب الكلام من عينات صوت 16 كيلوهرتز أحادية
    func transcribe(_ samples: [Float], language: SpeechLanguage, vocabulary: String,
                    report: @escaping @Sendable (Stage) -> Void) async throws -> [SpeechSegment] {
        let k = try await load(report)
        var prompt: [Int]?
        let vocab = vocabulary.trimmingCharacters(in: .whitespacesAndNewlines)
        if !vocab.isEmpty, let tok = k.tokenizer {
            prompt = tok.encode(text: " " + vocab).filter { $0 < tok.specialTokens.specialTokenBegin }
        }
        let options = DecodingOptions(
            verbose: false,
            task: .transcribe,
            language: language == .auto ? nil : language.rawValue,
            temperature: 0,
            temperatureFallbackCount: 3,
            usePrefillPrompt: true,
            detectLanguage: language == .auto,
            skipSpecialTokens: true,
            wordTimestamps: true,
            promptTokens: prompt,
            chunkingStrategy: .vad
        )
        report(.listening(0))
        let watcher = Task {
            while !Task.isCancelled {
                report(.listening(min(0.99, k.progress.fractionCompleted)))
                try? await Task.sleep(nanoseconds: 400_000_000)
            }
        }
        defer { watcher.cancel() }
        let results = try await k.transcribe(audioArray: samples, decodeOptions: options)
        var segs: [SpeechSegment] = []
        for r in results {
            for s in r.segments {
                let words = (s.words ?? []).map {
                    SpeechSegment.Word(text: $0.word, start: Double($0.start), end: Double($0.end), prob: Double($0.probability))
                }
                segs.append(SpeechSegment(text: s.text, start: Double(s.start), end: Double(s.end), words: words,
                                          noSpeechProb: Double(s.noSpeechProb), avgLogprob: Double(s.avgLogprob),
                                          compressionRatio: Double(s.compressionRatio)))
            }
        }
        return segs
    }

    /// يحرر الذاكرة بعد الانتهاء (النموذج كبير)
    func unload() { kit = nil }
}

/// يستخرج صوت الكلام من المشروع على الخط الزمني نفسه (مع القص والسرعة)، بدون الموسيقى
enum SpeechAudio {
    static func samples(project: Project, mediaFolder: URL) async throws -> [Float] {
        var p = project
        p.texts = []
        p.stickers = []
        p.audios = p.audios.filter { $0.name.hasPrefix("تعليق") }
        let built = try await CompositionBuilder.build(project: p, mediaFolder: mediaFolder,
                                                       render: CGSize(width: 320, height: 320), fps: 30, textImages: [:])
        let tracks = built.asset.tracks(withMediaType: .audio).filter { t in
            guard let ct = t as? AVCompositionTrack else { return true }
            return !ct.segments.isEmpty
        }
        guard !tracks.isEmpty else { throw err("لا يوجد صوت في الفيديو") }
        let reader = try AVAssetReader(asset: built.asset)
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 16000,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsNonInterleaved: false,
            AVLinearPCMIsBigEndianKey: false,
        ]
        let out = AVAssetReaderAudioMixOutput(audioTracks: tracks, audioSettings: settings)
        out.audioMix = built.audioMix
        out.alwaysCopiesSampleData = false
        guard reader.canAdd(out) else { throw err("تعذّر قراءة الصوت") }
        reader.add(out)
        guard reader.startReading() else { throw reader.error ?? err("تعذّر قراءة الصوت") }
        var samples: [Float] = []
        samples.reserveCapacity(Int(project.duration * 16000) + 16000)
        while let sb = out.copyNextSampleBuffer() {
            guard let bb = CMSampleBufferGetDataBuffer(sb) else { continue }
            let len = CMBlockBufferGetDataLength(bb)
            guard len > 0 else { continue }
            var chunk = [Float](repeating: 0, count: len / 4)
            chunk.withUnsafeMutableBytes { _ = CMBlockBufferCopyDataBytes(bb, atOffset: 0, dataLength: len, destination: $0.baseAddress!) }
            samples += chunk
        }
        if reader.status == .failed { throw reader.error ?? err("تعذّر قراءة الصوت") }
        let peak = samples.reduce(Float(0)) { max($0, abs($1)) }
        guard peak > 0.002 else { throw err("الصوت صامت، لا يوجد كلام") }
        // توحيد المستوى حتى يسمع النموذج الكلام الخافت جيداً
        if peak < 0.5 { let g = min(8, 0.7 / peak); for i in samples.indices { samples[i] *= g } }
        return samples
    }

    private static func err(_ m: String) -> NSError {
        NSError(domain: "laqta", code: 70, userInfo: [NSLocalizedDescriptionKey: m])
    }
}
