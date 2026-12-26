import AudioToolbox
import AVFoundation
import UIKit

/// السماعات والمايكات على الآيفون نفسه
final class SelfSound {
    static let shared = SelfSound(); typealias Reply = ([String: Any]) -> Void
    private var out: AVAudioEngine?, mic: AVAudioEngine?, rec: AVAudioRecorder?, player: AVAudioPlayer?, vol: NSKeyValueObservation?
    private let file = FileManager.default.temporaryDirectory.appendingPathComponent("fahis-voice.m4a")
    private var s: AVAudioSession { AVAudioSession.sharedInstance() }
    static let bands: [Double] = [500, 1000, 2000, 3000, 4000, 6000]

    private func route(_ ear: Bool, measure: Bool = false) throws {
        try s.setCategory(.playAndRecord, mode: measure ? .measurement : .default, options: ear ? [] : [.defaultToSpeaker])
        try s.setActive(true); try s.overrideOutputAudioPort(ear ? .none : .speaker)
    }
    private func play(_ hz: Double, _ to: Double, _ len: Double) throws {
        out?.stop(); let e = AVAudioEngine(), sr = e.outputNode.outputFormat(forBus: 0).sampleRate
        guard sr > 0, let f = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 1) else { throw NSError(domain: "لا يوجد مخرج صوت", code: 1) }
        var pos = 0.0, ph = 0.0
        let n = AVAudioSourceNode(format: f) { _, _, c, l in
            let b = UnsafeMutableAudioBufferListPointer(l)
            for i in 0..<Int(c) {
                let k = min(1, pos / len), h = to > 0 ? hz * pow(to / hz, k) : hz; ph += 2 * .pi * h / sr; if ph > 2 * .pi { ph -= 2 * .pi }
                let env = max(0, min(1, pos * 50, (len - pos) * 50)); pos += 1 / sr
                for x in b { x.mData!.assumingMemoryBound(to: Float.self)[i] = Float(sin(ph) * env) * 0.6 }
            }
            return noErr
        }
        e.attach(n); e.connect(n, to: e.mainMixerNode, format: f); try e.start(); out = e
    }
    func tone(_ side: String, _ r: Reply) {
        do { try route(side == "ear"); if side == "sweep" { try play(150, 12000, 6) } else { try play(side == "ear" ? 1000 : 440, 0, 1.6) }; r(["ok": true]) } catch { r(["ok": false, "err": error.localizedDescription]) }
    }
    static func power(_ x: [Float], _ hz: Double, _ sr: Double) -> Double {
        guard x.count > 256 else { return -120 }
        let w = 2 * cos(2 * .pi * hz / sr); var a = 0.0, b = 0.0; let n = Double(x.count)
        for (i, v) in x.enumerated() { let q = Double(v) * (0.5 - 0.5 * cos(2 * .pi * Double(i) / n)) + w * a - b; b = a; a = q }
        return 10 * log10(max(1e-14, (a * a + b * b - w * a * b) / (n * n) * 16))
    }
    private func allowed(_ f: @escaping (Bool) -> Void) { s.requestRecordPermission { ok in DispatchQueue.main.async { f(ok) } } }
    private func listen(_ f: @escaping ([Float], Double) -> Void) throws {
        stopMic(); let e = AVAudioEngine(), m = e.inputNode.outputFormat(forBus: 0); guard m.sampleRate > 0, m.channelCount > 0 else { throw NSError(domain: "لا يوجد مايك", code: 2) }
        e.inputNode.installTap(onBus: 0, bufferSize: 2048, format: m) { b, _ in guard let p = b.floatChannelData?[0] else { return }; f(Array(UnsafeBufferPointer(start: p, count: Int(b.frameLength))), m.sampleRate) }
        try e.start(); mic = e
    }
    private func stopMic() { mic?.inputNode.removeTap(onBus: 0); mic?.stop(); mic = nil }

    func measure(_ r: @escaping Reply) {
        allowed { ok in guard ok else { return r(["done": true, "err": "mic"]) }
            DispatchQueue.global(qos: .userInitiated).async {
                let l = NSLock(); var buf: [Float] = [], sr = 48000.0
                func grab(_ t: Double) -> [Float] { l.lock(); buf = []; l.unlock(); Thread.sleep(forTimeInterval: t); l.lock(); defer { l.unlock() }; return buf }
                var res: [String: [Double]] = [:], silent = false
                do {
                    for k in ["ear", "spk"] {
                        try self.route(k == "ear", measure: true); try self.listen { x, q in l.lock(); buf += x; sr = q; l.unlock() }
                        Thread.sleep(forTimeInterval: 0.6); let quiet = grab(0.6), noise = SelfSound.bands.map { SelfSound.power(quiet, $0, sr) }; silent = (quiet.map { abs($0) }.max() ?? 0) == 0
                        res[k] = try SelfSound.bands.enumerated().map { i, hz in try self.play(hz, 0, 1); Thread.sleep(forTimeInterval: 0.25); return ((SelfSound.power(grab(0.5), hz, sr) - noise[i]) * 10).rounded() / 10 }
                        self.stopMic()
                    }
                    r(["done": true, "ear": res["ear"]!, "spk": res["spk"]!, "silent": silent])
                } catch { r(["done": true, "err": error.localizedDescription]) }
                self.stop()
            } }
    }
    private func name(_ d: AVAudioSessionDataSourceDescription) -> String {
        switch d.orientation { case .some(.bottom): return "السفلي"; case .some(.front): return "الأمامي"; case .some(.back): return "الخلفي"; case .some(.top): return "العلوي"; default: return d.dataSourceName } }
    private func pick(_ i: Int) throws -> [String] {
        try route(false); guard let b = s.availableInputs?.first(where: { $0.portType == .builtInMic }) else { return [] }
        try s.setPreferredInput(b); let d = b.dataSources ?? []; if i < d.count { try b.setPreferredDataSource(d[i]) }; return d.map(name)
    }
    func level(_ i: Int, _ r: @escaping Reply) {
        allowed { ok in guard ok else { return r(["err": "mic"]) }
            do { let n = try self.pick(i); r(["mics": n, "i": i]); try self.listen { x, _ in r(["db": 20 * log10(max(1e-6, sqrt(x.reduce(0) { $0 + Double($1 * $1) } / Double(max(1, x.count)))))]) } } catch { r(["err": error.localizedDescription]) } }
    }
    func record(_ i: Int, _ r: @escaping Reply) {
        allowed { ok in guard ok else { return r(["err": "mic"]) }
            self.stopMic(); _ = try? self.pick(i)
            guard let k = try? AVAudioRecorder(url: self.file, settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 1]), k.record(forDuration: 4) else { return r(["err": "rec"]) }
            self.rec = k; DispatchQueue.main.asyncAfter(deadline: .now() + 4.3) { self.player = try? AVAudioPlayer(contentsOf: self.file); self.player?.play(); r(["playing": true, "secs": self.player?.duration ?? 0]) } }
    }
    func buttons(_ r: @escaping Reply) {
        try? s.setCategory(.ambient); try? s.setActive(true); r(["vol": Double(s.outputVolume)])
        vol = s.observe(\.outputVolume, options: [.old, .new]) { _, c in guard let a = c.oldValue, let b = c.newValue, a != b else { return }; r(["btn": b > a ? "up" : "down", "vol": Double(b)]) }
    }
    func stop() { out?.stop(); out = nil; stopMic(); rec?.stop(); rec = nil; player?.stop(); player = nil; vol = nil; try? FileManager.default.removeItem(at: file); try? s.setActive(false, options: .notifyOthersOnDeactivation) }
}
