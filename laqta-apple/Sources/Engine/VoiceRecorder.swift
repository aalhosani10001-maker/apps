import AVFoundation

/// تسجيل التعليق الصوتي من الميكروفون
@MainActor
final class VoiceRecorder: ObservableObject {
    @Published private(set) var recording = false
    @Published private(set) var elapsed = 0.0
    @Published private(set) var level: Float = 0
    private var rec: AVAudioRecorder?
    private var timer: Timer?
    private(set) var url: URL?

    static func prepareSession() {
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif
    }

    func start() async -> Bool {
        #if os(iOS)
        let ok = await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
            AVAudioSession.sharedInstance().requestRecordPermission { c.resume(returning: $0) }
        }
        guard ok else { return false }
        do {
            try AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .default,
                                                            options: [.defaultToSpeaker, .allowBluetooth])
            try AVAudioSession.sharedInstance().setActive(true)
        } catch { Diag.shared.log("جلسة التسجيل: \(error)"); return false }
        #else
        guard await AVCaptureDevice.requestAccess(for: .audio) else { return false }
        #endif
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("تعليق-\(UUID().uuidString.prefix(6)).m4a")
        do {
            let r = try AVAudioRecorder(url: u, settings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 44100,
                AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
            ])
            r.isMeteringEnabled = true
            guard r.record() else { return false }
            rec = r
            url = u
            recording = true
            elapsed = 0
            timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    guard let self, let r = self.rec else { return }
                    r.updateMeters()
                    self.elapsed = r.currentTime
                    self.level = max(0, min(1, (r.averagePower(forChannel: 0) + 50) / 50))
                }
            }
            return true
        } catch {
            Diag.shared.log("فشل بدء التسجيل: \(error)")
            return false
        }
    }

    func stop() -> URL? {
        timer?.invalidate()
        timer = nil
        rec?.stop()
        rec = nil
        recording = false
        Self.prepareSession()
        return url
    }
}
