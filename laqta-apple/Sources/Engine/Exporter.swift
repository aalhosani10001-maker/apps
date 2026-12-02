import AVFoundation
import SwiftUI

struct ExportSettings: Equatable {
    enum Resolution: Int, CaseIterable, Identifiable {
        case p480 = 480, p720 = 720, p1080 = 1080, p1440 = 1440, p2160 = 2160
        var id: Int { rawValue }
        var title: String {
            switch self {
            case .p480: return "٤٨٠"
            case .p720: return "٧٢٠"
            case .p1080: return "١٠٨٠"
            case .p1440: return "١٤٤٠"
            case .p2160: return "٢١٦٠"
            }
        }
        /// معدل البت التقريبي بالميغابت عند ٣٠ إطاراً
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

    func start(project: Project, store: ProjectStore, settings: ExportSettings) {
        guard state != .running else { return }
        state = .running
        progress = 0
        Platform.keepAwake(true)
        Task {
            defer { Platform.keepAwake(false) }
            do {
                let pid = project.id
                let built = try await CompositionBuilder.build(
                    project: project, mediaURL: { store.mediaURL(pid, $0) },
                    shortSide: CGFloat(settings.resolution.rawValue), fps: settings.fps)
                let preset = settings.codec == .hevc ? AVAssetExportPresetHEVCHighestQuality
                                                      : AVAssetExportPresetHighestQuality
                guard let s = AVAssetExportSession(asset: built.asset, presetName: preset) else {
                    throw NSError(domain: "laqta", code: 1,
                                  userInfo: [NSLocalizedDescriptionKey: "الجهاز لا يدعم هذا الإعداد"])
                }
                let df = DateFormatter()
                df.dateFormat = "yyyyMMdd-HHmmss"
                let out = FileManager.default.temporaryDirectory
                    .appendingPathComponent("لقطة-\(df.string(from: Date())).mp4")
                try? FileManager.default.removeItem(at: out)
                s.outputURL = out
                s.outputFileType = .mp4
                s.videoComposition = built.videoComposition
                s.audioMix = built.audioMix
                s.shouldOptimizeForNetworkUse = true
                session = s
                Diag.shared.log("تصدير \(Int(built.renderSize.width))×\(Int(built.renderSize.height)) \(settings.fps) \(settings.codec.rawValue)")

                let poll = Task { @MainActor in
                    while !Task.isCancelled {
                        self.progress = Double(s.progress)
                        try? await Task.sleep(nanoseconds: 200_000_000)
                    }
                }
                await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
                    s.exportAsynchronously { c.resume() }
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

    func cancel() { session?.cancelExport() }
    func reset() { state = .idle; progress = 0 }
}
