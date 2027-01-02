import Foundation

enum Arabic {
    private static let map: [Character: Character] = ["أ": "ا", "إ": "ا", "آ": "ا", "ٱ": "ا", "ى": "ي", "ئ": "ي", "ؤ": "و", "ة": "ه",
        "٠": "0", "١": "1", "٢": "2", "٣": "3", "٤": "4", "٥": "5", "٦": "6", "٧": "7", "٨": "8", "٩": "9"]

    /// توحيد الحروف وحذف التشكيل، للمقارنة فقط
    static func fold(_ s: String) -> String {
        var out = ""
        for u in s.lowercased().unicodeScalars {
            if (0x064B...0x0652).contains(u.value) || u.value == 0x0640 || u.value == 0x0670 { continue }
            let c = Character(u); out.append(map[c] ?? c)
        }
        return out
    }

    /// الأرقام دائماً 0-9 في الشاشة
    static func digits(_ s: String) -> String {
        guard s.unicodeScalars.contains(where: { (0x0660...0x066C).contains($0.value) || (0x06F0...0x06F9).contains($0.value) }) else { return s }
        var o = String.UnicodeScalarView()
        for u in s.unicodeScalars {
            switch u.value {
            case 0x0660...0x0669: o.append(Unicode.Scalar(u.value - 0x0660 + 48)!)
            case 0x06F0...0x06F9: o.append(Unicode.Scalar(u.value - 0x06F0 + 48)!)
            case 0x066A: o.append("%")
            case 0x066B: o.append(".")
            case 0x066C: o.append(",")
            default: o.append(u)
            }
        }
        return String(o)
    }

    /// تنظيف الجواب: الأرقام وعلامات الهروب الزائدة
    static func clean(_ s: String) -> String { digits(s).replacingOccurrences(of: "\\\\([#_*~])", with: "$1", options: .regularExpression) }

    /// يحذف المقابل الإنجليزي بين قوسين مثل (Action Plan) من رد عربي، خارج كتل الكود
    static func noLatin(_ s: String) -> String {
        s.components(separatedBy: "```").enumerated().map { $0.offset % 2 == 1 ? $0.element : $0.element.replacingOccurrences(of: " ?\\([A-Za-z][A-Za-z '&/-]*\\)", with: "", options: .regularExpression) }.joined(separator: "```")
    }
    private static let wantsLatin = ["انجليز", "ترجم", "برمج", "كود", "prompt"]
    static func asksLatin(_ q: String) -> Bool { q.range(of: "[A-Za-z]", options: .regularExpression) != nil || wantsLatin.contains { fold(q).contains($0) } }

    static let stop: Set<String> = Set("""
    من في علي الي عن مع هل ما ماذا متي اين كيف كم لماذا ليش ليه شو وش ايش شنو وين هو هي هم انت انا نحن هذا هذه ذلك تلك الذي التي اللي كل كان كانت يكون ان او ثم لا لم لن قد بعد قبل عند عندي عندك لي لك له لها به بها فيه فيها منه منها يا اي ابي ابغي اريد ممكن لو سمحت عطني اعطني اكتب لخص اشرح قول قل خبرني علمني هات ابغاك ابيك الان شي شيء غير بس يعني حق مال
    the a an of in on to is are was what who when where how why for and or my your i you me it this that
    """.split(whereSeparator: { $0 == " " || $0 == "\n" }).map { fold(String($0)) })

    private static let heads = ["وال", "بال", "كال", "فال", "لل", "ال"]
    private static let tails = ["هما", "كما", "ات", "ون", "ين", "ان", "ها", "هم", "كم", "نا", "وا", "يه", "ه", "ي", "ك", "ا"]

    static func stem(_ w: String) -> String {
        guard let f = w.unicodeScalars.first, (0x0600...0x06FF).contains(f.value) else {
            return w.count > 4 && w.hasSuffix("s") ? String(w.dropLast()) : w
        }
        var s = w
        for h in heads where s.hasPrefix(h) && s.count - h.count >= 3 { s = String(s.dropFirst(h.count)); break }
        for t in tails where s.hasSuffix(t) && s.count - t.count >= 3 { s = String(s.dropLast(t.count)); break }
        return s
    }

    static func words(_ s: String) -> [String] { fold(s).split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init) }

    /// جذوع الكلمات المهمة
    static func terms(_ s: String) -> [String] {
        words(s).filter { ($0.count > 1 || $0.first!.isNumber) && !stop.contains($0) }.map(stem)
    }
}

/// بحث محلي بالكلمات مع وزن الندرة (BM25)
struct Index {
    struct Hit { let at: Int; let score: Double; let cover: Double }
    private var tf: [[String: Int]] = [], len: [Int] = [], df: [String: Int] = [:]
    private var avg = 1.0

    init(_ texts: [String]) {
        for t in texts {
            let w = Arabic.terms(t); var m: [String: Int] = [:]
            for x in w { m[x, default: 0] += 1 }
            for k in m.keys { df[k, default: 0] += 1 }
            tf.append(m); len.append(w.count)
        }
        avg = max(1, Double(len.reduce(0, +)) / Double(max(1, len.count)))
    }

    func find(_ q: String, top: Int = 4, cover min: Double = 0.34) -> [Hit] {
        let t = Array(Set(Arabic.terms(q))); guard !t.isEmpty, !tf.isEmpty else { return [] }
        let n = Double(tf.count)
        func idf(_ x: String) -> Double { let d = Double(df[x] ?? 0); return log(1 + (n - d + 0.5) / (d + 0.5)) }
        let all = t.map(idf).reduce(0, +)
        var out: [Hit] = []
        for i in tf.indices {
            var s = 0.0, c = 0.0
            for x in t {
                guard let f = tf[i][x] else { continue }
                let w = idf(x), d = Double(f)
                s += w * d * 2.2 / (d + 1.2 * (0.25 + 0.75 * Double(len[i]) / avg)); c += w
            }
            if s > 0, c / Swift.max(all, 0.0001) >= min { out.append(Hit(at: i, score: s, cover: c / all)) }
        }
        return Array(out.sorted { $0.score > $1.score }.prefix(top))
    }
}

enum Chunks {
    /// تقطيع النص لمقاطع متقاربة الطول عند حدود الفقرات والجمل
    static func cut(_ text: String, size: Int = 700) -> [String] {
        var out: [String] = [], cur = ""
        func flush() { let t = cur.trimmingCharacters(in: .whitespacesAndNewlines); if !t.isEmpty { out.append(t) }; cur = "" }
        for para in text.components(separatedBy: "\n") {
            let p = para.trimmingCharacters(in: .whitespaces)
            if p.isEmpty { if cur.count > size / 2 { flush() }; continue }
            if cur.count + p.count <= size { cur += (cur.isEmpty ? "" : "\n") + p; continue }
            if p.count <= size { flush(); cur = p; continue }
            for w in p.split(separator: " ") {
                if cur.count + w.count > size || (cur.count > size * 2 / 3 && (cur.hasSuffix(".") || cur.hasSuffix("؟"))) { flush() }
                cur += (cur.isEmpty ? "" : " ") + w.prefix(size)
            }
        }
        flush(); return out
    }
}
