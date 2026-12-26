import AVFoundation
import CoreAudio
import Foundation

/// اختبار السماعات والمايك: نغمة لكل جهة، وقياسها بالمايك نفسه
final class Sound {
    static let shared = Sound()
    typealias Reply = ([String: Any]) -> Void
    private var out: AVAudioEngine?, mic: AVAudioEngine?, player: AVAudioPlayer?, rec: AVAudioRecorder?
    private let file = FileManager.default.temporaryDirectory.appendingPathComponent("fahis-voice.m4a")
    private var phase = 0.0
    private struct Tone { var hz = 0.0, to = 0.0, len = 1.0, left = true, right = true, pos = 0.0 }

    static func output() -> [String: Any] {
        var id = AudioDeviceID(0), n = UInt32(MemoryLayout<AudioDeviceID>.size)
        var a = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: 0)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &n, &id) == noErr, id != 0 else { return ["none": true] }
        var t = UInt32(0); n = 4; a.mSelector = kAudioDevicePropertyTransportType; AudioObjectGetPropertyData(id, &a, 0, nil, &n, &t)
        var name: Unmanaged<CFString>?; n = UInt32(MemoryLayout<Unmanaged<CFString>?>.size); a.mSelector = kAudioObjectPropertyName; AudioObjectGetPropertyData(id, &a, 0, nil, &n, &name)
        return ["name": (name?.takeRetainedValue() as String?) ?? "", "builtIn": t == kAudioDeviceTransportTypeBuiltIn]
    }
    static func volume(_ set: Int? = nil) -> Int? {
        let s = set.map { "set volume output volume \($0) without output muted\n" } ?? ""
        var e: NSDictionary?; let r = NSAppleScript(source: s + "output volume of (get volume settings)")?.executeAndReturnError(&e)
        return e == nil ? r.map { Int($0.int32Value) } : nil
    }

    private func play(_ t: Tone, gain: Float = 0.5) throws {
        stopTone(); let e = AVAudioEngine(), sr = e.outputNode.outputFormat(forBus: 0).sampleRate
        guard sr > 0, let f = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 2) else { throw NSError(domain: "لا يوجد مخرج صوت", code: 1) }
        var x = t, ph = 0.0
        let node = AVAudioSourceNode(format: f) { _, _, count, list in
            let b = UnsafeMutableAudioBufferListPointer(list)
            for i in 0..<Int(count) {
                let k = min(1, x.pos / x.len), hz = x.to > 0 ? x.hz * pow(x.to / x.hz, k) : x.hz
                ph += 2 * .pi * hz / sr; if ph > 2 * .pi { ph -= 2 * .pi }
                let env = min(1, x.pos * 50, max(0, (x.len - x.pos) * 50)); x.pos += 1 / sr
                let s = Float(sin(ph) * env) * gain
                for c in 0..<b.count { b[c].mData!.assumingMemoryBound(to: Float.self)[i] = (c == 0 ? x.left : x.right) ? s : 0 }
            }
            return noErr
        }
        e.attach(node); e.connect(node, to: e.mainMixerNode, format: f); try e.start(); out = e
    }
    func stopTone() { out?.stop(); out = nil }

    func tone(_ side: String, sweep: Bool, reply: Reply) {
        var t = Tone(); t.left = side != "R"; t.right = side != "L"; t.hz = sweep ? 100 : 440; t.to = sweep ? 12000 : 0; t.len = sweep ? 6 : 1.6
        do { try play(t); reply(["ok": true]) } catch { reply(["ok": false, "err": "\(error.localizedDescription)"]) }
    }

    static func access(_ kind: AVMediaType, _ done: @escaping (Bool) -> Void) {
        switch AVCaptureDevice.authorizationStatus(for: kind) {
        case .authorized: done(true)
        case .notDetermined: AVCaptureDevice.requestAccess(for: kind) { ok in DispatchQueue.main.async { done(ok) } }
        default: done(false)
        }
    }

    private func listen(_ block: @escaping ([Float], Double) -> Void) throws {
        stopMic(); let e = AVAudioEngine(), f = e.inputNode.outputFormat(forBus: 0)
        guard f.sampleRate > 0, f.channelCount > 0 else { throw NSError(domain: "لا يوجد مايك", code: 2) }
        e.inputNode.installTap(onBus: 0, bufferSize: 4096, format: f) { b, _ in
            guard let p = b.floatChannelData?[0] else { return }
            block(Array(UnsafeBufferPointer(start: p, count: Int(b.frameLength))), f.sampleRate)
        }
        try e.start(); mic = e
    }
    func stopMic() { mic?.inputNode.removeTap(onBus: 0); mic?.stop(); mic = nil }

    static func power(_ x: [Float], _ hz: Double, _ sr: Double) -> Double {
        guard x.count > 256 else { return -120 }
        let w = 2 * cos(2 * .pi * hz / sr); var a = 0.0, b = 0.0; let n = Double(x.count)
        for (i, v) in x.enumerated() { let h = 0.5 - 0.5 * cos(2 * .pi * Double(i) / n); let s = Double(v) * h + w * a - b; b = a; a = s }
        return 10 * log10(max(1e-14, (a * a + b * b - w * a * b) / (n * n) * 16))
    }
    static let bands: [Double] = [250, 500, 1000, 2000, 4000, 8000]

    /// يقيس كل جهة بست نغمات: ارتفاعها فوق ضجيج المكان
    func measure(_ reply: @escaping Reply) {
        Sound.access(.audio) { ok in
            guard ok else { return reply(["done": true, "err": "mic"]) }
            DispatchQueue.global(qos: .userInitiated).async {
                let old = Sound.volume(); _ = Sound.volume(60)
                defer { if let v = old { _ = Sound.volume(v) }; self.stopTone(); self.stopMic() }
                let lock = NSLock(); var buf: [Float] = [], sr = 48000.0
                func grab(_ s: Double) -> [Float] { lock.lock(); buf = []; lock.unlock(); Thread.sleep(forTimeInterval: s); lock.lock(); defer { lock.unlock() }; return buf }
                do {
                    try self.listen { x, r in lock.lock(); buf += x; sr = r; lock.unlock() }
                    Thread.sleep(forTimeInterval: 0.6)
                    let quiet = grab(0.8); let noise = Sound.bands.map { Sound.power(quiet, $0, sr) }
                    var res: [String: [Double]] = [:]
                    for side in ["L", "R"] {
                        var a: [Double] = []
                        for (i, hz) in Sound.bands.enumerated() {
                            var t = Tone(); t.hz = hz; t.len = 1; t.left = side == "L"; t.right = side == "R"
                            try self.play(t); Thread.sleep(forTimeInterval: 0.25)
                            a.append(Sound.power(grab(0.5), hz, sr) - noise[i])
                            reply(["side": side, "i": i])
                        }
                        res[side] = a.map { ($0 * 10).rounded() / 10 }
                    }
                    let peak = quiet.map { abs($0) }.max() ?? 0
                    reply(["done": true, "L": res["L"]!, "R": res["R"]!, "silent": peak == 0, "out": Sound.output()])
                } catch { reply(["done": true, "err": error.localizedDescription]) }
            }
        }
    }

    func level(_ reply: @escaping Reply) {
        Sound.access(.audio) { ok in
            guard ok else { return reply(["err": "mic"]) }
            do { try self.listen { x, _ in
                let r = sqrt(x.reduce(0) { $0 + Double($1 * $1) } / Double(max(1, x.count)))
                reply(["db": 20 * log10(max(1e-6, r))])
            } } catch { reply(["err": error.localizedDescription]) }
        }
    }
    func record(_ reply: @escaping Reply) {
        Sound.access(.audio) { ok in
            guard ok else { return reply(["err": "mic"]) }
            self.stopMic()
            let s: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 1]
            guard let r = try? AVAudioRecorder(url: self.file, settings: s), r.record(forDuration: 4) else { return reply(["err": "تعذر التسجيل"]) }
            self.rec = r
            DispatchQueue.main.asyncAfter(deadline: .now() + 4.3) {
                self.player = try? AVAudioPlayer(contentsOf: self.file); self.player?.play(); reply(["playing": true, "secs": self.player?.duration ?? 0])
            }
        }
    }
    func stop() { stopTone(); stopMic(); rec?.stop(); rec = nil; player?.stop(); player = nil; try? FileManager.default.removeItem(at: file) }
}
