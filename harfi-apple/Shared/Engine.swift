import Foundation

struct Guess: Equatable {
    var text: String
    var cost: Float
    var completion: Bool
    var correction = false   // هذا ما سيوضع عند المسافة
    var literal = false      // ما كتبه المستخدم حرفياً
    var emoji = false
    var over: String? = nil  // النص الذي يحل محله عند الاختيار (اختصار أو إيميل)
    var mail = false
}

/// غلاف المحرك: قاموس لكل لغة + التصحيحات الثابتة + ما تعلّمه من المستخدم
final class Engine {
    static let shared = Engine()
    private(set) var lang = Layouts.get("ar")
    private var dict: OpaquePointer?
    private(set) var centers: [String: (Float, Float)] = [:]
    private var learned = SharedBox.learned()
    private var dirty = 0
    private let fixes: [String: [String: String]] = (try? JSONDecoder().decode([String: [String: String]].self, from: Res.data("fixes", "json"))) ?? [:]
    /// كلمات لا تُقترح أبداً، وتُكتب إذا كتبها المستخدم بنفسه
    private static let never: Set<String> = ["nazi", "nazis", "nazism"]
    var ready: Bool { dict != nil }

    func use(_ id: String) {
        if dict != nil, lang.id == id { return }
        lang = Layouts.get(id)
        if let d = dict { hf_close(d) }
        dict = Res.bundle.url(forResource: id, withExtension: "bin").flatMap { hf_open($0.path) }
        var c: [String: (Float, Float)] = [:]
        for rows in [lang.rows, lang.shift ?? []] {
            for (y, r) in rows.enumerated() {
                let n = r.scalarCount
                for x in 0..<n where c[r.scalar(x)] == nil {
                    c[r.scalar(x)] = (Float(lang.cols - n) / 2 + Float(x) + 0.5, Float(y) * 1.35 + 0.5)
                }
            }
        }
        setCenters(c)
        loadUser()
    }

    /// أماكن المفاتيح الفعلية كما رُسمت
    func setCenters(_ c: [String: (Float, Float)]) {
        centers = c
        guard let d = dict else { return }
        var ch: [UInt16] = [], xs: [Float] = [], ys: [Float] = []
        for (k, p) in c { if let u = k.utf16.first { ch.append(u); xs.append(p.0); ys.append(p.1) } }
        hf_keys(d, ch, xs, ys, Int32(ch.count))
    }

    private func loadUser() {
        guard let d = dict else { return }
        hf_user_clear(d)
        for (w, n) in (learned.words[lang.id] ?? [:]) where n >= 2 {
            let u = w.u16
            hf_user_add(d, u, Int32(u.count), Int32(n))
        }
    }

    // MARK: السؤال
    private func run(_ max: Int, _ body: (OpaquePointer, UnsafeMutablePointer<hf_result>) -> Int32) -> [hf_result] {
        guard let d = dict else { return [] }
        var buf = [hf_result](repeating: hf_result(), count: max)
        let n = buf.withUnsafeMutableBufferPointer { body(d, $0.baseAddress!) }
        return Array(buf.prefix(Int(n)))
    }
    private func text(_ r: hf_result) -> String {
        withUnsafeBytes(of: r.text) { String(decoding: $0.bindMemory(to: UInt16.self).prefix(Int(r.len)), as: UTF16.self) }
    }
    func low(_ s: String) -> String { s.lowercased(with: lang.locale) }
    func zipf(_ w: String) -> Float { let u = w.u16; return dict.map { hf_zipf($0, u, Int32(u.count)) } ?? 0 }

    /// تصحيح ثابت معروف (لاكن ← لكن)؛ soft = يُقترح فقط
    func fix(_ w: String) -> (text: String, soft: Bool)? {
        guard let f = fixes[lang.id]?[low(w)] else { return nil }
        let soft = f.hasPrefix("?")
        let t = soft ? String(f.dropFirst()) : f
        return t == w ? nil : (t, soft)
    }

    func guesses(_ typed: String, prev: String, touches: [(Float, Float)]?, strength: Int) -> [Guess] {
        let t = typed.u16, p = prev.u16
        guard !t.isEmpty, t.count <= 30 else { return [] }
        var xs: [Float]?, ys: [Float]?
        if let q = touches, q.count == t.count { xs = q.map(\.0); ys = q.map(\.1) }
        let rs = run(10) { d, out in
            if let xs, let ys { return hf_suggest(d, t, Int32(t.count), xs, ys, p, Int32(p.count), out, 10) }
            return hf_suggest(d, t, Int32(t.count), nil, nil, p, Int32(p.count), out, 10)
        }
        var list = rs.map { Guess(text: match(typed, text($0)), cost: $0.cost, completion: $0.completion != 0) }
        if strength > 0, let d = dict {
            let i = rs.withUnsafeBufferPointer { hf_autocorrect(d, t, Int32(t.count), $0.baseAddress, Int32(rs.count), Int32(strength)) }
            if i >= 0 { list[Int(i)].correction = true }
            // london ← London
            else if lang.id == "en", let k = list.firstIndex(where: { !$0.completion && $0.cost < 0.001 }), list[k].text != typed, low(typed) == typed { list[k].correction = true }
        }
        list.removeAll { Self.never.contains($0.text.lowercased()) && $0.text.lowercased() != typed.lowercased() }
        if let f = fix(typed) {
            for i in list.indices { list[i].correction = list[i].correction && f.soft }
            list.removeAll { $0.text == f.text }
            list.insert(Guess(text: match(typed, f.text), cost: 0, completion: false, correction: !f.soft && strength > 0), at: 0)
        }
        return list
    }

    /// يحافظ على حالة الأحرف التي بدأ بها المستخدم
    private func match(_ typed: String, _ w: String) -> String {
        guard lang.cased, let f = typed.first, f.isUppercase else { return w }
        if typed.count > 1, typed == typed.uppercased(with: lang.locale) { return w.uppercased(with: lang.locale) }
        return w.prefix(1).uppercased(with: lang.locale) + w.dropFirst()
    }

    func next(after prev: String, max: Int = 6) -> [String] {
        let mine = (learned.pairs[lang.id]?[low(prev)] ?? [:]).filter { $0.value >= 2 }.sorted { $0.value > $1.value }.prefix(2).map(\.key)
        let p = prev.u16
        let base = run(12) { hf_next($0, p, Int32(p.count), $1, 12) }.map(text)
        var out: [String] = []
        for w in mine + base where !out.contains(w) && !(w.count == 1 && w != "I" && w != "a") { out.append(w) }
        return Array(out.prefix(max))
    }

    func glide(_ path: [(Float, Float)], prev: String) -> [String] {
        let xs = path.map(\.0), ys = path.map(\.1), p = prev.u16
        return run(6) { hf_glide($0, xs, ys, Int32(xs.count), p, Int32(p.count), $1, 6) }.map(text)
    }

    // MARK: التعلّم
    func learn(_ word: String, after prev: String, force: Bool = false) {
        guard word.count >= 2, word.count <= 24, word.allSatisfy({ $0.isLetter || $0 == "'" || $0 == "-" }) else { return }
        let id = lang.id, w = word
        if force || zipf(low(w)) == 0 || learned.words[id]?[w] != nil {
            learned.words[id, default: [:]][w, default: 0] += force ? 2 : 1
            if learned.words[id]![w]! >= 2 { loadUser() }
            if learned.words[id]!.count > 1500 { learned.words[id] = learned.words[id]!.filter { $0.value > 1 } }
        }
        if !prev.isEmpty {
            learned.pairs[id, default: [:]][low(prev), default: [:]][w, default: 0] += 1
            if learned.pairs[id]!.count > 3000 {
                learned.pairs[id] = learned.pairs[id]!.compactMapValues { let k = $0.filter { $0.value > 1 }; return k.isEmpty ? nil : k }
            }
        }
        dirty += 1
        if dirty >= 25 { flush() }
    }
    func flush() {
        guard dirty > 0 else { return }
        dirty = 0
        learned.updated = Date()
        SharedBox.save(learned)
    }
    func reload() { if dirty == 0 { learned = SharedBox.learned(); loadUser() } }
    static func forgetAll() {
        var l = Learned(); l.updated = Date()
        SharedBox.save(l)
        shared.dirty = 0; shared.learned = l; shared.loadUser()
    }
    var learnedCount: Int { learned.words.values.reduce(0) { $0 + $1.filter { $0.value > 1 }.count } }
}
