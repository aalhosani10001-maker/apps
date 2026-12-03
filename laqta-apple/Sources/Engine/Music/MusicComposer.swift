import Foundation
import AVFoundation

struct MusicRequest: Sendable {
    var mood: MusicMood
    var energy: Double      // 0 هادئة … 1 قوية
    var duration: Double    // بالثواني
    var seed: UInt64
}

/// «مؤلف لقطة»: يؤلف مقطوعة كاملة بطول الفيديو على الجهاز، بلا إنترنت ولا نماذج
/// المقدمة ← بناء ← ذروة ← استراحة ← ذروة أخيرة ← خاتمة، والإيقاع يُضبط ليطابق الطول تماماً
enum MusicComposer {
    static let maxDuration = 600.0

    static func compose(_ req: MusicRequest, progress: @Sendable (Double) -> Void) throws -> URL {
        let duration = min(maxDuration, max(6, req.duration))
        var rng = SeededRNG(req.seed)
        let st = MusicStyle.of(req.mood)

        // السرعة: نقرّبها حتى يكون عدد المقاطع الموسيقية صحيحاً فتنتهي الموسيقى مع آخر لقطة
        let baseBpm = rng.range(st.bpm.lowerBound, st.bpm.upperBound)
        let bars = max(2, Int((duration / (240 / baseBpm)).rounded()))
        let bpm = 240 * Double(bars) / duration
        let beat = 60 / bpm, bar = 4 * beat
        let root = 48 + rng.pick(st.roots)
        let synth = MusicSynth(seconds: duration, seed: req.seed)

        func pitch(_ d: Int, base: Int) -> Int {
            let n = st.scale.count
            let o = Int(floor(Double(d) / Double(n)))
            return base + st.scale[((d % n) + n) % n] + 12 * o
        }
        func voicing(_ deg: Int, center: Double) -> [Int] {
            var tones = [0, 2, 4].map { pitch(deg + $0, base: root) }
            if st.sevenths && deg != 4 { tones.append(pitch(deg + 6, base: root)) }
            var best = tones, score = Double.infinity
            for inv in 0..<tones.count {
                var v = tones
                for k in 0..<inv { v[k] += 12 }
                v.sort()
                for sh in [-24, -12, 0, 12, 24] {
                    let w = v.map { $0 + sh }
                    guard let lo = w.first, let hi = w.last, lo >= 52, hi <= 79 else { continue }
                    let m = Double(w.reduce(0, +)) / Double(w.count)
                    let s = abs(m - center)
                    if s < score { score = s; best = w }
                }
            }
            return best
        }
        func bassNote(_ deg: Int) -> Int {
            var b = pitch(deg, base: root - 12)
            while b > 50 { b -= 12 }
            while b < 36 { b += 12 }
            return b
        }

        // خريطة الطاقة لكل جملة (4 مقاطع)
        let phrases = Int(ceil(Double(bars) / 4))
        var levels = [Int](repeating: 2, count: phrases)
        if phrases == 1 {
            levels[0] = req.energy > 0.6 ? 3 : 2
        } else {
            let mid = Array(1..<max(1, phrases - 1))
            let cycle = [2, 3, 3, 4, 4, 2, 3, 4, 4, 3]
            for (k, p) in mid.enumerated() {
                levels[p] = mid.count <= 4 ? 2 + Int((2.0 * Double(k + 1) / Double(mid.count)).rounded()) : cycle[k % cycle.count]
            }
            if let last = mid.last, mid.count > 4 { levels[last] = 4 }
            let shift = req.energy < 0.34 ? -1 : req.energy > 0.7 ? 1 : 0
            for p in mid { levels[p] = max(1, min(st.maxLevel, levels[p] + shift)) }
            levels[0] = req.energy > 0.8 ? 2 : 1
            levels[phrases - 1] = 2
        }

        let progA = rng.pick(st.progressions)
        var progB = rng.pick(st.progressions)
        if progB == progA { progB = st.progressions[(st.progressions.firstIndex(of: progA)! + 1) % st.progressions.count] }
        var motifs = [makeMotif(&rng, slow: st.slowMelody), makeMotif(&rng, slow: st.slowMelody)]

        var center = 64.0
        var melodyDeg = 7 + rng.int(3)
        let jitter = 0.006

        for b in 0..<bars {
            let p = b / 4, inP = b % 4
            let lv = levels[p]
            let t0 = Double(b) * bar
            let isLast = b == bars - 1
            let useB = phrases > 2 && (p / 2) % 2 == 1 && p != phrases - 1
            let prog = useB ? progB : progA
            let deg = isLast ? 0 : prog[inP]
            let v = voicing(deg, center: center)
            center = center * 0.6 + Double(v.reduce(0, +)) / Double(v.count) * 0.4 + 0.0
            let h = { (x: Double) -> Double in x + rng.range(-jitter, jitter) }
            let vel = { (x: Double) -> Double in x * rng.range(0.88, 1.08) }

            // مقاطع طويلة: نجدد اللحن كل 8 جمل حتى لا يتكرر
            if inP == 0 && p > 0 && p % 8 == 0 { motifs[p / 8 % 2] = makeMotif(&rng, slow: st.slowMelody) }

            // الوسادة والوتريات
            if st.pad { for n in v { synth.pad(midi: n - 12, at: t0, dur: bar * 1.02, vel: lv >= 3 ? 0.8 : 1, strings: false) } }
            if st.strings && (lv >= 3 || isLast || (lv >= 2 && req.mood == .cinematic)) {
                for n in v { synth.pad(midi: n, at: t0, dur: bar, vel: lv >= 4 ? 1 : 0.75, strings: true) }
                synth.pad(midi: v[0] - 12, at: t0, dur: bar, vel: 0.8, strings: true)
            }

            if isLast {
                // خاتمة: وتر رئيسي ممدود
                for (i, n) in v.enumerated() { synth.note(st.chord, midi: n, at: t0 + Double(i) * 0.03, dur: bar, vel: 0.6, pan: Float(i) * 0.2 - 0.2, send: 0.4) }
                synth.bass(midi: bassNote(0), at: t0, dur: bar, vel: 0.7)
                if st.drums != .none && levels[p] >= 2 {
                    synth.drum(st.drums == .arabic ? .doum : .kick, at: t0, vel: 0.8)
                    synth.drum(.crash, at: t0, vel: 0.6)
                }
                continue
            }

            // المصاحبة
            comp(synth, st, v: v, lv: lv, t0: t0, beat: beat, h: h, vel: vel)

            // الباص
            if lv >= 2 || st.pattern == .strum {
                let bn = bassNote(deg)
                switch st.bass {
                case .sub:
                    synth.bass(midi: bn, at: t0, dur: lv >= 4 ? bar * 0.5 : bar * 0.95, vel: 0.8)
                    if lv >= 4 { synth.bass(midi: bn, at: t0 + 2 * beat, dur: bar * 0.48, vel: 0.7) }
                case .pop:
                    let step = lv >= 3 ? 0.5 : 1.0
                    var x = 0.0
                    while x < 4 {
                        let up = lv >= 4 && (x == 1.5 || x == 3.5)
                        synth.bass(midi: bn + (up ? 12 : 0), at: h(t0 + x * beat), dur: beat * step * 0.8, vel: vel(x == 0 ? 0.9 : 0.7))
                        x += step
                    }
                case .arabic:
                    for x in [0.0, 1.0, 2.0] where lv >= 2 || x == 0 {
                        synth.bass(midi: bn, at: h(t0 + x * beat), dur: beat * 0.6, vel: vel(x == 0 ? 0.9 : 0.6))
                    }
                }
            }

            // الإيقاع
            drums(synth, st.drums, lv: lv, t0: t0, beat: beat, inP: inP, phraseStart: inP == 0, h: h, vel: vel)
            if inP == 3, p + 1 < phrases, levels[p + 1] == 4, lv < 4, st.drums != .none, st.drums != .soft {
                synth.riser(at: t0, dur: bar, vel: 1)
            }

            // اللحن
            if lv >= 3 || (lv >= 2 && st.slowMelody && st.drums == .none) {
                let motif = motifs[useB ? 1 : 0]
                let half = inP % 2
                let chordDegs = Set([deg, deg + 2, deg + 4].map { (($0 % 7) + 7) % 7 })
                for (k, m) in motif.enumerated() where Int(m.pos / 4) == half {
                    melodyDeg += m.step
                    if melodyDeg > 12 { melodyDeg -= 3 }
                    if melodyDeg < 2 { melodyDeg += 3 }
                    var d = melodyDeg
                    let strong = m.pos.truncatingRemainder(dividingBy: 2) == 0
                    let finalNote = inP == 3 && k == motif.count - 1
                    if strong || finalNote {
                        d = nearest(d) { chordDegs.contains((($0 % 7) + 7) % 7) && (!finalNote || (($0 % 7) + 7) % 7 == deg % 7) }
                    }
                    if let allowed = st.melodySteps { d = nearest(d) { allowed.contains((($0 % 7) + 7) % 7) } }
                    melodyDeg = d
                    let midi = pitch(d, base: root + 12)
                    let start = t0 + (m.pos - Double(half) * 4) * beat
                    let dur = finalNote ? bar - (m.pos - Double(half) * 4) * beat : m.len * beat
                    synth.note(st.lead, midi: midi, at: h(start), dur: dur * 0.95, vel: vel(lv >= 4 ? 0.85 : 0.7), pan: 0.1, send: 0.4)
                }
            }
            progress(Double(b + 1) / Double(bars) * 0.75)
        }

        synth.applyReverb(amount: st.reverb)
        progress(0.85)
        synth.master(fadeOut: min(4, max(1.5, bar)))
        let url = try write(synth)
        progress(1)
        return url
    }

    // MARK: المصاحبة

    private static func comp(_ s: MusicSynth, _ st: MusicStyle, v: [Int], lv: Int, t0: Double, beat: Double,
                             h: @escaping (Double) -> Double, vel: @escaping (Double) -> Double) {
        let inst = st.chord
        switch st.pattern {
        case .arp:
            if lv <= 1 {
                for (i, n) in v.enumerated() { s.note(inst, midi: n, at: h(t0 + Double(i) * 0.04), dur: beat * 3.8, vel: vel(0.45), pan: -0.15, send: 0.35) }
                return
            }
            let up = v + [v[0] + 12]
            let order = [0, 1, 2, up.count - 1, 2, 1, up.count - 1, 2].map { min($0, up.count - 1) }
            for k in 0..<8 {
                let n = up[order[k]]
                s.note(inst, midi: n, at: h(t0 + Double(k) * beat * 0.5), dur: beat * 1.2, vel: vel(k == 0 ? 0.6 : 0.42), pan: -0.2, send: 0.35)
            }
        case .offbeat:
            if lv <= 1 {
                for x in [0.0, 2.0] { for n in v { s.note(inst, midi: n, at: h(t0 + x * beat), dur: beat * 1.6, vel: vel(0.4), pan: -0.2, send: 0.25) } }
                return
            }
            for x in [0.5, 1.5, 2.5, 3.5] {
                for (i, n) in v.enumerated() { s.note(inst, midi: n, at: h(t0 + x * beat + Double(i) * 0.008), dur: beat * 0.35, vel: vel(0.42), pan: -0.25, send: 0.22) }
            }
        case .ostinato:
            let r = v[0], f = v.count > 2 ? v[2] : v[0] + 7
            let cells = [r, f, r + 12, f, r, f, r + 12, f + 12]
            let step = lv >= 3 ? 0.5 : 1.0
            var x = 0.0, k = 0
            while x < 4 {
                s.note(inst, midi: cells[k % cells.count] - (st.drums == .epic ? 12 : 0), at: h(t0 + x * beat), dur: beat * step * 0.9,
                       vel: vel(lv <= 1 ? 0.38 : 0.5), pan: 0.25, send: 0.25)
                x += step; k += 1
            }
        case .strum:
            // إيقاع المقسوم على العود
            let r = v[0]
            let hits: [(Double, Int)] = lv <= 1 ? [(0, r), (2, r + 7)] : [(0, r), (0.5, r + 7), (1.5, r + 12), (2, r), (3, r + 7)]
            for (x, n) in hits {
                s.note(inst, midi: n - 12, at: h(t0 + x * beat), dur: beat * 0.9, vel: vel(x == 0 ? 0.6 : 0.45), pan: -0.25, send: 0.25)
            }
        }
    }

    // MARK: الإيقاع

    private static func drums(_ s: MusicSynth, _ kit: DrumKit, lv: Int, t0: Double, beat: Double, inP: Int, phraseStart: Bool,
                              h: @escaping (Double) -> Double, vel: @escaping (Double) -> Double) {
        func at(_ x: Double) -> Double { h(t0 + x * beat) }
        let fill = inP == 3 && lv >= 3
        switch kit {
        case .none:
            return
        case .soft:
            guard lv >= 3 else { return }
            s.drum(.kick, at: at(0), vel: vel(0.7)); s.drum(.kick, at: at(2), vel: vel(0.6))
            for k in 0..<8 { s.drum(.shaker, at: at(Double(k) * 0.5), vel: vel(k % 2 == 0 ? 0.5 : 0.8)) }
            if lv >= 4 {
                s.drum(.clap, at: at(1), vel: vel(0.55)); s.drum(.clap, at: at(3), vel: vel(0.55))
                if phraseStart { s.drum(.crash, at: at(0), vel: 0.5) }
            }
        case .pop:
            guard lv >= 2 else { return }
            for k in 0..<8 { s.drum(.hat, at: at(Double(k) * 0.5), vel: vel(lv >= 3 ? (k % 2 == 0 ? 0.7 : 0.45) : 0.35)) }
            s.drum(.kick, at: at(0), vel: vel(0.9))
            guard lv >= 3 else { return }
            s.drum(.kick, at: at(2), vel: vel(0.85))
            if lv >= 4 { s.drum(.kick, at: at(2.5), vel: vel(0.6)); s.drum(.openHat, at: at(3.5), vel: vel(0.5)) }
            s.drum(.snare, at: at(1), vel: vel(0.8)); s.drum(.clap, at: at(1), vel: vel(0.5))
            if fill {
                for x in [3.0, 3.25, 3.5, 3.75] { s.drum(.snare, at: at(x), vel: vel(0.45 + (x - 3) * 0.5)) }
            } else {
                s.drum(.snare, at: at(3), vel: vel(0.8)); s.drum(.clap, at: at(3), vel: vel(0.5))
            }
            if phraseStart && lv >= 4 { s.drum(.crash, at: at(0), vel: 0.7) }
        case .epic:
            if lv <= 2 { if phraseStart || inP == 2 { s.drum(.boom, at: at(0), vel: vel(0.7)) }; return }
            s.drum(.boom, at: at(0), vel: vel(0.9))
            s.drum(.tom, at: at(2.5), vel: vel(0.6))
            for k in 0..<8 { s.drum(.hat, at: at(Double(k) * 0.5), vel: vel(0.35)) }
            if lv >= 4 {
                s.drum(.tom, at: at(1.5), vel: vel(0.6)); s.drum(.boom, at: at(2), vel: vel(0.8))
                s.drum(.snare, at: at(1), vel: vel(0.8)); s.drum(.snare, at: at(3), vel: vel(0.8))
                if phraseStart { s.drum(.crash, at: at(0), vel: 0.8) }
            }
            if fill { for x in [3.0, 3.25, 3.5, 3.75] { s.drum(.tom, at: at(x), vel: vel(0.5 + (x - 3) * 0.6)) } }
        case .sport:
            guard lv >= 2 else { return }
            for x in [0.0, 1, 2, 3] { s.drum(.kick, at: at(x), vel: vel(lv >= 3 ? 0.95 : 0.7)) }
            guard lv >= 3 else { return }
            for x in [0.5, 1.5, 2.5, 3.5] { s.drum(lv >= 4 ? .openHat : .hat, at: at(x), vel: vel(0.55)) }
            if lv >= 4 { for k in 0..<16 { s.drum(.hat, at: at(Double(k) * 0.25), vel: vel(0.3)) } }
            s.drum(.clap, at: at(1), vel: vel(0.8)); s.drum(.clap, at: at(3), vel: vel(0.8))
            if fill { for k in 0..<8 { s.drum(.snare, at: at(2 + Double(k) * 0.25), vel: vel(0.3 + Double(k) * 0.07)) } }
            if phraseStart && lv >= 4 { s.drum(.crash, at: at(0), vel: 0.8) }
        case .arabic:
            // المقسوم: دم تك - تك دم - تك -
            s.drum(.doum, at: at(0), vel: vel(0.9))
            guard lv >= 2 else { return }
            s.drum(.doum, at: at(2), vel: vel(0.8))
            for x in [0.5, 1.5, 3.0] { s.drum(.tak, at: at(x), vel: vel(0.7)) }
            guard lv >= 3 else { return }
            for x in [1.0, 2.5, 3.5] { s.drum(.tak, at: at(x), vel: vel(0.35)) }
            for k in 0..<16 { s.drum(.shaker, at: at(Double(k) * 0.25), vel: vel(k % 4 == 0 ? 0.6 : 0.35)) }
            if lv >= 4 { s.drum(.clap, at: at(1), vel: vel(0.7)); s.drum(.clap, at: at(3), vel: vel(0.7)) }
        }
    }

    // MARK: اللحن

    struct MotifNote { var pos: Double; var len: Double; var step: Int }

    /// جملة لحنية من مقطعين: إيقاع من قوالب + اتجاه حركة عشوائي ناعم
    private static func makeMotif(_ rng: inout SeededRNG, slow: Bool) -> [MotifNote] {
        let slowR: [[(Double, Double)]] = [
            [(0, 1.5), (1.5, 0.5), (2, 2), (4, 1), (5, 1), (6, 2)],
            [(0, 2), (2, 1), (3, 1), (4, 3), (7, 1)],
            [(0.5, 0.5), (1, 1), (2, 1.5), (3.5, 0.5), (4, 4)],
            [(0, 1), (1, 1), (2, 2), (4, 1.5), (5.5, 0.5), (6, 2)],
        ]
        let fastR: [[(Double, Double)]] = [
            [(0, 0.5), (0.5, 0.5), (1, 1), (2, 0.5), (2.5, 0.5), (3, 1), (4, 0.5), (4.5, 0.5), (5, 1), (6, 2)],
            [(0, 1), (1, 0.5), (1.5, 0.5), (2, 1), (3, 1), (4, 1.5), (5.5, 0.5), (6, 2)],
            [(0.5, 0.5), (1, 0.5), (1.5, 0.5), (2, 1), (3.5, 0.5), (4, 1), (5, 1), (6, 1), (7, 1)],
            [(0, 1.5), (1.5, 0.5), (2, 0.5), (2.5, 0.5), (3, 1), (4, 1.5), (5.5, 0.5), (6, 1), (7, 1)],
        ]
        let rhythm = rng.pick(slow ? slowR : fastR)
        let steps = [-2, -1, -1, 0, 1, 1, 1, 2, -3, 3]
        return rhythm.map { MotifNote(pos: $0.0, len: $0.1, step: rng.pick(steps)) }
    }

    private static func nearest(_ d: Int, _ ok: (Int) -> Bool) -> Int {
        for k in 0...6 {
            if ok(d - k) { return d - k }
            if ok(d + k) { return d + k }
        }
        return d
    }

    // MARK: الكتابة إلى ملف

    private static func write(_ s: MusicSynth) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("laqta-music-\(UUID().uuidString).m4a")
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: MusicSynth.sr,
            AVNumberOfChannelsKey: 2,
            AVEncoderBitRateKey: 192_000,
        ]
        let file = try AVAudioFile(forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
        guard let fmt = AVAudioFormat(standardFormatWithSampleRate: MusicSynth.sr, channels: 2),
              let buf = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: 32768),
              let ch = buf.floatChannelData else { throw NSError(domain: "laqta", code: 60) }
        var i = 0
        while i < s.count {
            let n = min(32768, s.count - i)
            for k in 0..<n { ch[0][k] = s.l[i + k]; ch[1][k] = s.r[i + k] }
            buf.frameLength = AVAudioFrameCount(n)
            try file.write(from: buf)
            i += n
        }
        return url
    }
}
