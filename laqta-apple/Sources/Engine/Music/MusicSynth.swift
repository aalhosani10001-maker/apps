import Foundation

/// آلات موسيقية مولّدة بالحساب (بلا عينات ولا تحميل) + لوحة مزج وصدى
final class MusicSynth {
    static let sr = 44100.0
    let count: Int
    var l: [Float]
    var r: [Float]
    var send: [Float]
    var rng: SeededRNG

    init(seconds: Double, seed: UInt64) {
        count = max(1, Int(seconds * Self.sr))
        l = [Float](repeating: 0, count: count)
        r = [Float](repeating: 0, count: count)
        send = [Float](repeating: 0, count: count)
        rng = SeededRNG(seed ^ 0xABCDEF)
    }

    static func hz(_ midi: Double) -> Double { 440 * pow(2, (midi - 69) / 12) }

    // MARK: المزج

    /// يضيف صوتاً يُولَّد عينة بعينة بدءاً من الزمن t
    @inline(__always)
    func add(at t: Double, frames: Int, gain: Float, pan: Float, send s: Float, _ gen: (Int) -> Float) {
        let start = Int((t * Self.sr).rounded())
        let a = max(0, start), end = min(count, start + frames)
        guard a < end else { return }
        let p = max(-1, min(1, pan))
        let gl = gain * sqrt(0.5 * (1 - p)), gr = gain * sqrt(0.5 * (1 + p)), gs = gain * s
        l.withUnsafeMutableBufferPointer { L in
            r.withUnsafeMutableBufferPointer { R in
                send.withUnsafeMutableBufferPointer { S in
                    for i in a..<end {
                        let v = gen(i - start)
                        L[i] += v * gl; R[i] += v * gr; S[i] += v * gs
                    }
                }
            }
        }
    }

    // MARK: مذبذب متخامد (جيبي يخفت أسّياً بعمليتي ضرب فقط لكل عينة)

    struct Damped {
        var a: Double, b: Double
        let c: Double, r2: Double
        init(freq: Double, decay: Double, amp: Double, phase: Double = 0) {
            let w = 2 * Double.pi * freq / MusicSynth.sr
            let r = exp(-decay / MusicSynth.sr)
            c = 2 * r * cos(w); r2 = r * r
            a = amp * sin(phase); b = amp / r * sin(phase - w)
        }
        @inline(__always) mutating func next() -> Double {
            let out = a
            let n = c * a - r2 * b
            b = a; a = n
            return out
        }
    }

    /// صوت من مجموعة نغمات جزئية (بيانو، ماريمبا، جرس، باص)
    func partials(_ list: [(Double, Double, Double)], at t: Double, hold: Double, release: Double,
                  gain: Float, pan: Float, send s: Float, attack: Double = 0.003, maxLen: Double = 6) {
        var osc = list.filter { $0.0 < 17000 }.map { Damped(freq: $0.0, decay: $0.2, amp: $0.1, phase: 0) }
        guard !osc.isEmpty else { return }
        let holdN = Int(hold * Self.sr)
        let frames = min(Int(maxLen * Self.sr), holdN + Int(release * 6 * Self.sr))
        let relK = exp(-1 / (max(0.01, release) * Self.sr))
        let atkN = max(1, attack * Self.sr)
        var rel = 1.0
        osc.withUnsafeMutableBufferPointer { O in
            add(at: t, frames: frames, gain: gain, pan: pan, send: s) { i in
                var v = 0.0
                for k in 0..<O.count { v += O[k].next() }
                if i > holdN { rel *= relK }
                let atk = Double(i) < atkN ? Double(i) / atkN : 1
                return Float(v * rel * atk)
            }
        }
    }

    // MARK: الآلات

    func note(_ inst: Instrument, midi: Int, at t: Double, dur: Double, vel: Double, pan: Float, send s: Float) {
        let f = Self.hz(Double(midi))
        let g = Float(vel)
        switch inst {
        case .piano:
            let low = pow(261.6 / f, 0.35)
            var list: [(Double, Double, Double)] = []
            for h in 1...7 {
                let hd = Double(h)
                let fh = f * hd * sqrt(1 + 0.00025 * hd * hd)
                let amp = (h == 1 ? 1 : 0.55) / pow(hd, 1.15) * (h > 3 && f > 600 ? 0.5 : 1)
                list.append((fh, amp, (0.55 + 0.6 * hd) / low))
            }
            partials(list, at: t, hold: dur, release: 0.28, gain: g * 0.32, pan: pan, send: s)
        case .marimba:
            partials([(f, 1, 3.5), (f * 4, 0.3, 14), (f * 9.9, 0.08, 40)], at: t, hold: max(dur, 0.5), release: 0.12,
                     gain: g * 0.42, pan: pan, send: s, attack: 0.002)
        case .bell:
            partials([(f, 1, 1.8), (f * 2, 0.35, 2.6), (f * 2.76, 0.45, 3.2), (f * 5.4, 0.2, 6), (f * 8.93, 0.08, 9)],
                     at: t, hold: max(dur, 0.8), release: 0.5, gain: g * 0.22, pan: pan, send: s, attack: 0.002)
        case .pluck:
            pluck(f, at: t, dur: dur, gain: g * 0.42, pan: pan, send: s, damp: 0.995, bright: 0.55)
        case .oud:
            pluck(f, at: t, dur: dur, gain: g * 0.5, pan: pan, send: s, damp: 0.993, bright: 0.85)
        }
    }

    func bass(midi: Int, at t: Double, dur: Double, vel: Double) {
        let f = Self.hz(Double(midi))
        partials([(f, 1, 0.5), (f * 2, 0.4, 1.4), (f * 3, 0.14, 3)], at: t, hold: dur, release: 0.07,
                 gain: Float(vel) * 0.55, pan: 0, send: 0.02, attack: 0.006, maxLen: dur + 0.5)
    }

    /// وتر مقروص (خوارزمية كارپلس-سترونغ): جيتار، عود، هارب
    func pluck(_ f: Double, at t: Double, dur: Double, gain: Float, pan: Float, send s: Float, damp: Double, bright: Double) {
        let n = max(2, Int((Self.sr / f - 0.5).rounded()))
        var buf = [Float](repeating: 0, count: n)
        var prev: Float = 0
        let b = Float(bright)
        for i in 0..<n { prev = b * rng.noise() + (1 - b) * prev; buf[i] = prev }
        let frames = min(Int((dur + 1.2) * Self.sr), Int(3.5 * Self.sr))
        let holdN = Int(dur * Self.sr)
        let relK = Float(exp(-1 / (0.09 * Self.sr)))
        let d = Float(damp) * 0.5
        var idx = 0
        var rel: Float = 1
        buf.withUnsafeMutableBufferPointer { B in
            add(at: t, frames: frames, gain: gain, pan: pan, send: s) { i in
                let cur = B[idx]
                let nx = B[idx + 1 == n ? 0 : idx + 1]
                B[idx] = d * (cur + nx)
                idx += 1; if idx == n { idx = 0 }
                if i > holdN { rel *= relK }
                return cur * rel
            }
        }
    }

    // MARK: الوسائد والوتريات (جدول موجة بثلاثة أصوات متباعدة قليلاً)

    static func table(harmonics: Int, tilt: Double) -> [Float] {
        let size = 2048
        var t = [Float](repeating: 0, count: size)
        for h in 1...harmonics {
            let a = 1 / pow(Double(h), tilt)
            for i in 0..<size { t[i] += Float(a * sin(2 * .pi * Double(h * i) / Double(size))) }
        }
        let peak = t.map { abs($0) }.max() ?? 1
        return t.map { $0 / peak }
    }
    static let warm = table(harmonics: 12, tilt: 1.7)
    static let bright = table(harmonics: 22, tilt: 1.15)

    func pad(midi: Int, at t: Double, dur: Double, vel: Double, strings: Bool) {
        let tab = strings ? Self.bright : Self.warm
        let f = Self.hz(Double(midi))
        let attack = strings ? 0.35 : 0.9, release = strings ? 0.6 : 1.3
        let cutoff = strings ? 4200.0 : 1800.0
        let a = Float(1 - exp(-2 * Double.pi * cutoff / Self.sr))
        let frames = Int((dur + release * 4) * Self.sr)
        let holdN = Int(dur * Self.sr), atkN = attack * Self.sr
        let relK = exp(-1 / (release * Self.sr))
        for (k, cents) in [-7.0, 0, 7].enumerated() {
            let inc = f * pow(2, cents / 1200) / Self.sr * 2048
            var phase = rng.unit() * 2048
            var lp: Float = 0, rel = 1.0
            var vib = Damped(freq: 4.8 + Double(k) * 0.4, decay: 0, amp: strings ? 0.0035 : 0.0015, phase: rng.unit() * 6)
            tab.withUnsafeBufferPointer { T in
                add(at: t, frames: frames, gain: Float(vel) * (strings ? 0.055 : 0.07), pan: Float(k - 1) * 0.6,
                    send: strings ? 0.55 : 0.6) { i in
                    phase += inc * (1 + vib.next())
                    if phase >= 2048 { phase -= 2048 }
                    let i0 = Int(phase), fr = Float(phase - Double(i0))
                    let x = T[i0] + (T[(i0 + 1) & 2047] - T[i0]) * fr
                    lp += a * (x - lp)
                    if i > holdN { rel *= relK }
                    let env = Double(i) < atkN ? Double(i) / atkN : 1
                    return lp * Float(env * rel)
                }
            }
        }
    }

    // MARK: الإيقاع

    enum Drum { case kick, snare, hat, openHat, clap, shaker, doum, tak, boom, crash, tom }

    func drum(_ d: Drum, at t: Double, vel: Double) {
        let g = Float(vel)
        let sr = Self.sr
        switch d {
        case .kick:
            var ph = 0.0
            add(at: t, frames: Int(0.45 * sr), gain: g * 0.95, pan: 0, send: 0.04) { i in
                let x = Double(i) / sr
                ph += 2 * .pi * (44 + 90 * exp(-x / 0.03)) / sr
                let click = i < 90 ? self.rng.noise() * 0.25 * Float(1 - Double(i) / 90) : 0
                return Float(sin(ph) * exp(-x / 0.16)) + click
            }
        case .tom, .boom:
            let big = d == .boom
            var ph = 0.0, lp: Float = 0
            add(at: t, frames: Int((big ? 2.2 : 0.8) * sr), gain: g * (big ? 1.0 : 0.7), pan: big ? 0 : 0.15, send: big ? 0.45 : 0.25) { i in
                let x = Double(i) / sr
                ph += 2 * .pi * ((big ? 42 : 90) + (big ? 40 : 60) * exp(-x / 0.06)) / sr
                lp += 0.04 * (self.rng.noise() - lp)
                return Float(sin(ph) * exp(-x / (big ? 0.6 : 0.25))) + lp * Float(exp(-x / 0.08)) * 2
            }
        case .snare:
            var tone = Damped(freq: 190, decay: 22, amp: 0.5)
            var prev: Float = 0
            add(at: t, frames: Int(0.3 * sr), gain: g * 0.5, pan: 0.05, send: 0.28) { i in
                let n = self.rng.noise(); let hp = n - prev; prev = n
                return hp * Float(exp(-Double(i) / sr * 16)) * 0.7 + Float(tone.next())
            }
        case .hat, .openHat, .shaker:
            var prev: Float = 0
            let decay = d == .hat ? 55.0 : d == .openHat ? 8.0 : 28.0
            let atk = d == .shaker ? 0.012 * sr : 1
            add(at: t, frames: Int((d == .openHat ? 0.45 : 0.15) * sr), gain: g * (d == .shaker ? 0.12 : 0.14),
                pan: d == .shaker ? -0.35 : 0.3, send: 0.12) { i in
                let n = self.rng.noise(); let hp = n - prev; prev = n
                let env = min(1, Double(i) / atk) * exp(-Double(i) / sr * decay)
                return hp * Float(env)
            }
        case .clap:
            var prev: Float = 0, lp: Float = 0
            add(at: t, frames: Int(0.35 * sr), gain: g * 0.55, pan: -0.05, send: 0.35) { i in
                let n = self.rng.noise(); let hp = n - prev; prev = n
                lp += 0.35 * (hp - lp)
                let x = Double(i) / sr
                let burst = x < 0.03 ? exp(-fmod(x, 0.011) * 250) : exp(-(x - 0.03) * 13)
                return lp * Float(burst)
            }
        case .crash:
            var prev: Float = 0
            add(at: t, frames: Int(2.2 * sr), gain: g * 0.16, pan: 0.2, send: 0.5) { i in
                let n = self.rng.noise(); let hp = n - prev; prev = n
                return hp * Float(exp(-Double(i) / sr * 2.2))
            }
        case .doum:
            var b1 = Damped(freq: 92, decay: 6, amp: 1), b2 = Damped(freq: 185, decay: 14, amp: 0.25)
            var lp: Float = 0
            add(at: t, frames: Int(0.7 * sr), gain: g * 0.75, pan: 0, send: 0.15) { i in
                lp += 0.05 * (self.rng.noise() - lp)
                return Float(b1.next() + b2.next()) + lp * Float(exp(-Double(i) / sr * 40)) * 3
            }
        case .tak:
            var b = Damped(freq: 640, decay: 38, amp: 0.45)
            var prev: Float = 0
            add(at: t, frames: Int(0.18 * sr), gain: g * 0.42, pan: 0.12, send: 0.18) { i in
                let n = self.rng.noise(); let hp = n - prev; prev = n
                return Float(b.next()) + hp * Float(exp(-Double(i) / sr * 50)) * 0.6
            }
        }
    }

    /// صعود ضجيج قبل ذروة
    func riser(at t: Double, dur: Double, vel: Double) {
        let n = Int(dur * Self.sr)
        var lp: Float = 0
        add(at: t, frames: n, gain: Float(vel) * 0.22, pan: 0, send: 0.6) { i in
            let x = Double(i) / Double(n)
            let a = Float(0.01 + 0.5 * x * x)
            lp += a * (self.rng.noise() - lp)
            return lp * Float(x * x)
        }
    }

    // MARK: الصدى (فري ڤيرب)

    func applyReverb(amount: Float) {
        guard amount > 0 else { return }
        let n = count
        var wet = [Float](repeating: 0, count: n)
        let combs = [1116, 1188, 1277, 1356, 1422, 1491, 1557, 1617]
        let alls = [556, 441, 341, 225]
        let sendRMS = Self.rms(send)
        guard sendRMS > 0 else { return }
        for (ch, spread) in [0, 23].enumerated() {
            for i in 0..<n { wet[i] = 0 }
            send.withUnsafeBufferPointer { S in
                wet.withUnsafeMutableBufferPointer { W in
                    for len in combs { Self.comb(S, W, len: len + spread, fb: 0.86, damp: 0.25) }
                    for len in alls { Self.allpass(W, len: len + spread) }
                }
            }
            let g = amount * 1.6 * sendRMS / max(1e-9, Self.rms(wet))
            if ch == 0 { for i in 0..<n { l[i] += wet[i] * g } } else { for i in 0..<n { r[i] += wet[i] * g } }
        }
    }

    static func comb(_ inp: UnsafeBufferPointer<Float>, _ out: UnsafeMutableBufferPointer<Float>, len: Int, fb: Float, damp: Float) {
        var buf = [Float](repeating: 0, count: len)
        var idx = 0, store: Float = 0
        buf.withUnsafeMutableBufferPointer { B in
            for i in 0..<inp.count {
                let o = B[idx]
                store = o * (1 - damp) + store * damp
                B[idx] = inp[i] * 0.015 + store * fb
                idx += 1; if idx == len { idx = 0 }
                out[i] += o
            }
        }
    }

    static func allpass(_ io: UnsafeMutableBufferPointer<Float>, len: Int) {
        var buf = [Float](repeating: 0, count: len)
        var idx = 0
        buf.withUnsafeMutableBufferPointer { B in
            for i in 0..<io.count {
                let bo = B[idx], x = io[i]
                io[i] = bo - x
                B[idx] = x + bo * 0.5
                idx += 1; if idx == len { idx = 0 }
            }
        }
    }

    static func rms(_ a: [Float]) -> Float {
        guard !a.isEmpty else { return 0 }
        var s: Double = 0
        let step = max(1, a.count / 400_000)
        var k = 0
        var i = 0
        while i < a.count { s += Double(a[i] * a[i]); k += 1; i += step }
        return Float(sqrt(s / Double(max(1, k))))
    }

    // MARK: الإتقان النهائي: مستوى ثابت بلا تشويه + بداية ونهاية ناعمة

    func master(fadeOut: Double) {
        let level = max(Self.rms(l), Self.rms(r))
        guard level > 0 else { return }
        var peak: Float = 0
        for i in 0..<count { peak = max(peak, abs(l[i]), abs(r[i])) }
        let g = min(0.19 / level, 1.5 / max(peak, 1e-6))
        let fadeN = Int(fadeOut * Self.sr), inN = Int(0.02 * Self.sr)
        let norm = 1 / tanh(Float(1.5))
        for i in 0..<count {
            var e: Float = 1
            if i < inN { e = Float(i) / Float(inN) }
            let fromEnd = count - i
            if fromEnd < fadeN { let x = Float(fromEnd) / Float(fadeN); e *= x * x * (3 - 2 * x) }
            l[i] = tanh(l[i] * g) * norm * 0.89 * e
            r[i] = tanh(r[i] * g) * norm * 0.89 * e
        }
        send = []
    }
}
