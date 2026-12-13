import AVFoundation
import SwiftUI

struct ExportSettings: Equatable {
    enum Resolution: Int, CaseIterable, Identifiable {
        case p480 = 480, p720 = 720, p1080 = 1080, p1440 = 1440, p2160 = 2160
        var id: Int { rawValue }
        var title: String {
            switch self {
            case .p480: return "480"
            case .p720: return "720"
            case .p1080: return "1080"
            case .p1440: return "1440"
            case .p2160: return "2160"
            }
        }
        /// معدل البت التقريبي بالميغابت عند 30 إطاراً
        var baseMbps: Double {
            switch self {
            case .p480: return 2.5
            case .p720: return 6
            case .p1080: return 12
            case .p1440: return 22
            case .p2160: return 45
            }
        }
    }

    enum Codec: String, CaseIterable, Identifiable {
        case h264, hevc
        var id: String { rawValue }
        var title: String { self == .h264 ? "متوافق مع الكل" : "أصغر حجماً" }
    }

    static let fpsOptions: [Int32] = [24, 25, 30, 50, 60]

    /// ماذا نصدّر: كل واحد بروحه
    enum Kind: String, CaseIterable, Identifiable {
        case video, audio, captions
        var id: String { rawValue }
        var title: String {
            switch self {
            case .video: return "فيديو"
            case .audio: return "صوت"
            case .captions: return "ترجمة"
            }
        }
    }
    enum AudioMode: String, CaseIterable, Identifiable {
        case full, noMusic
        var id: String { rawValue }
        var title: String { self == .full ? "الصوت كامل" : "بدون الموسيقى" }
    }
    enum CaptionFormat: String, CaseIterable, Identifiable {
        case srt, txt
        var id: String { rawValue }
        var title: String { self == .srt ? "ملف ترجمة بالتوقيت" : "نص فقط" }
    }

    var kind: Kind = .video
    var burnCaptions = true
    var audioMode: AudioMode = .full
    var captionFormat: CaptionFormat = .srt

    var resolution: Resolution = .p1080
    var fps: Int32 = 30
    var codec: Codec = .h264

    /// الحجم المتوقع بالميغابايت
    func estimatedMB(duration: Double) -> Double {
        var v = resolution.baseMbps * pow(Double(fps) / 30.0, 0.75)
        if codec == .hevc { v *= 0.55 }
        return (v + 0.16) * duration / 8.0
    }
}

@MainActor
final class ExportJob: ObservableObject {
    enum State: Equatable { case idle, running, done(URL), failed(String) }

    @Published var progress: Double = 0
    @Published var state: State = .idle
    private var session: AVAssetExportSession?

    private static func stamp() -> String {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "yyyyMMdd-HHmmss"
        return df.string(from: Date())
    }

    func start(project: Project, store: ProjectStore, settings: ExportSettings) {
        guard state != .running else { return }
        if settings.kind == .captions { exportCaptions(project, settings); return }
        state = .running
        progress = 0
        Platform.keepAwake(true)
        Task {
            defer { Platform.keepAwake(false) }
            do {
                let s: AVAssetExportSession
                let out: URL
                if settings.kind == .audio {
                    var p = project
                    p.texts = []; p.stickers = []
                    if settings.audioMode == .noMusic { p.audios = p.audios.filter { $0.name.hasPrefix("تعليق") } }
                    let built = try await CompositionBuilder.build(project: p, mediaFolder: store.mediaFolder(project.id),
                                                                   render: CGSize(width: 320, height: 320), fps: 30, textImages: [:])
                    guard let ss = AVAssetExportSession(asset: built.asset, presetName: AVAssetExportPresetAppleM4A) else {
                        throw NSError(domain: "laqta", code: 1, userInfo: [NSLocalizedDescriptionKey: "تعذّر تصدير الصوت"])
                    }
                    out = FileManager.default.temporaryDirectory.appendingPathComponent("لقطة-صوت-\(Self.stamp()).m4a")
                    try? FileManager.default.removeItem(at: out)
                    ss.outputURL = out
                    ss.outputFileType = .m4a
                    ss.audioMix = built.audioMix
                    s = ss
                    Diag.shared.log("تصدير صوت \(settings.audioMode.rawValue)")
                } else {
                    var p = project
                    if !settings.burnCaptions { p.texts.removeAll { $0.caption } }
                    let built = try await CompositionBuilder.make(
                        project: p, mediaFolder: store.mediaFolder(project.id),
                        shortSide: CGFloat(settings.resolution.rawValue), fps: settings.fps)
                    let preset = settings.codec == .hevc ? AVAssetExportPresetHEVCHighestQuality
                                                          : AVAssetExportPresetHighestQuality
                    guard let ss = AVAssetExportSession(asset: built.asset, presetName: preset) else {
                        throw NSError(domain: "laqta", code: 1,
                                      userInfo: [NSLocalizedDescriptionKey: "الجهاز لا يدعم هذا الإعداد"])
                    }
                    out = FileManager.default.temporaryDirectory.appendingPathComponent("لقطة-\(Self.stamp()).mp4")
                    try? FileManager.default.removeItem(at: out)
                    ss.outputURL = out
                    ss.outputFileType = .mp4
                    ss.videoComposition = built.videoComposition
                    ss.audioMix = built.audioMix
                    ss.shouldOptimizeForNetworkUse = true
                    s = ss
                    Diag.shared.log("تصدير \(Int(built.renderSize.width))×\(Int(built.renderSize.height)) \(settings.fps) \(settings.codec.rawValue)")
                }
                session = s

                let poll = Task { @MainActor in
                    while !Task.isCancelled {
                        self.progress = Double(s.progress)
                        try? await Task.sleep(nanoseconds: 200_000_000)
                    }
                }
                await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
                    s.exportAsynchronously { @Sendable in c.resume() }
                }
                poll.cancel()
                session = nil
                switch s.status {
                case .completed:
                    progress = 1
                    state = .done(out)
                    Diag.shared.log("اكتمل التصدير")
                case .cancelled:
                    state = .idle
                default:
                    throw s.error ?? NSError(domain: "laqta", code: 2,
                                             userInfo: [NSLocalizedDescriptionKey: "فشل التصدير"])
                }
            } catch {
                Diag.shared.log("فشل التصدير: \(error)")
                state = .failed(error.localizedDescription)
            }
        }
    }

    /// الترجمة: ملف فوري بلا معالجة
    private func exportCaptions(_ project: Project, _ settings: ExportSettings) {
        let lines = project.captionLines
        guard !lines.isEmpty else {
            state = .failed("لا توجد ترجمة بعد. استخدم «الكلام لنص» في المحرر أولاً")
            return
        }
        do {
            let srt = settings.captionFormat == .srt
            let url = try CaptionBuilder.writeFile(srt ? CaptionBuilder.srt(lines) : CaptionBuilder.plain(lines),
                                                   name: "لقطة-ترجمة-\(Self.stamp())", ext: srt ? "srt" : "txt")
            Diag.shared.log("تصدير ترجمة \(lines.count) سطر")
            progress = 1
            state = .done(url)
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    func cancel() { session?.cancelExport() }
    func reset() { state = .idle; progress = 0 }
}
