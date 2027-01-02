import Foundation
#if canImport(FoundationModels) && !targetEnvironment(simulator)
import FoundationModels
#endif

/// عمليات على النص: التحسين والزخرفة
enum TextOps {
    static let enders: Set<Character> = [".", "،", "؛", "؟", "!", "?", ",", ";", ":", "…"]
    static func isArabic(_ s: String) -> Bool { s.unicodeScalars.contains { (0x600...0x6FF).contains($0.value) } }
    static func isWordChar(_ c: Character) -> Bool {
        c.isLetter || c == "'" || c == "’" || c == "-" || c == "\u{200C}" || c.unicodeScalars.allSatisfy { $0.properties.generalCategory == .nonspacingMark || $0.properties.generalCategory == .spacingMark }
    }

    /// ما كُتب من إيميل قبل المؤشر: حروف إنجليزية وأرقام وعلامات الإيميل
    static func mailToken(_ s: String) -> String {
        String(s.reversed().prefix { $0.isASCII && ($0.isLetter || $0.isNumber || "._%+-@".contains($0)) }.reversed())
    }
    static func isMail(_ s: String) -> Bool {
        s.range(of: #"^[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}$"#, options: .regularExpression) != nil
    }
    static let mailDomains = ["gmail.com", "hotmail.com", "outlook.com", "icloud.com", "yahoo.com", "live.com", "googlemail.com", "msn.com", "me.com", "proton.me"]

    /// آخر كلمة قبل المؤشر
    static func lastWord(_ s: String) -> String {
        // الكلمة تنتهي عند تغيّر الكتابة: «شيئاhello» كلمتان
        let ar = s.last.map { isArabic(String($0)) } ?? false
        var w = String(s.reversed().prefix { isWordChar($0) && (!$0.isLetter || isArabic(String($0)) == ar) }.reversed())
        while let f = w.first, f == "-" || f == "'" { w.removeFirst() }
        return w
    }
    /// الكلمة التي تسبق الكلمة الحالية في نفس الجملة، أو فارغة عند بداية الجملة، أو nil إذا لا سياق
    static func previous(_ s: String, current: String) -> String {
        var h = s.dropLast(current.count)
        var spaced = false
        while let l = h.last, l == " " { h = h.dropLast(); spaced = true }
        guard spaced, let l = h.last, isWordChar(l) else { return "" }
        return lastWord(String(h))
    }

    /// تحسين بلا إنترنت: همزات وأخطاء شائعة وكلمات ملتصقة ومسافات وعلامات ترقيم
    static func improve(_ text: String, engine: Engine) -> String {
        var lines: [String] = []
        for line in text.components(separatedBy: "\n") {
            var out = "", prev = ""
            var word = ""
            func flush() {
                guard !word.isEmpty else { return }
                var w = word
                if word.count > 1 || engine.lang.id == "en" {
                    if let f = engine.fix(word) { w = f.text }
                    else if let g = engine.guesses(word, prev: prev, touches: nil, strength: 2).first(where: { $0.correction }) { w = g.text }
                }
                out += w
                prev = lastWord(w)
                word = ""
            }
            for c in line {
                if isWordChar(c) { word.append(c); continue }
                flush()
                if enders.contains(c) { prev = "" }
                out.append(c)
            }
            flush()
            lines.append(spacing(out))
        }
        return lines.joined(separator: "\n")
    }

    static func spacing(_ s: String) -> String {
        let ar = isArabic(s)
        var out: [Character] = []
        let cs = Array(s)
        for (i, c0) in cs.enumerated() {
            var c = c0
            let before = out.last, after = i + 1 < cs.count ? cs[i + 1] : nil
            let betweenDigits = (before?.isNumber ?? false) && (after?.isNumber ?? false)
            let inLink = before.map { !$0.isWhitespace } ?? false && (after.map { $0.isASCII && $0.isLetter } ?? false) && (c == "." || c == ":")
            if ar, !betweenDigits, !inLink { if c == "," { c = "،" } else if c == "?" { c = "؟" } else if c == ";" { c = "؛" } }
            if c == " ", before == " " { continue }
            if enders.contains(c), !betweenDigits, !inLink {
                while out.last == " " { out.removeLast() }
                out.append(c)
                if let a = after, a != " ", !enders.contains(a), a != ")", a != "\"", a != "»", a != "/" { out.append(" ") }
                continue
            }
            out.append(c)
        }
        var r = String(out).trimmingCharacters(in: .whitespaces)
        if ar, let last = r.last, isWordChar(last) {
            let first = r.split(separator: " ").first.map(String.init) ?? ""
            if ["هل", "كيف", "متى", "أين", "وين", "كم", "لماذا", "ليش", "شو", "شلونك"].contains(first) { r += "؟" }
        }
        if !ar, let f = r.first, f.isLowercase { r = f.uppercased() + r.dropFirst() }
        return r
    }

    // MARK: الزخرفة
    static let styles: [(name: String, make: (String) -> String)] = [
        ("تطويل", { kashida($0) }),
        ("تطويل مضاعف", { kashida($0, 2) }),
        ("بين نجمتين", { "✦ \($0) ✦" }),
        ("بين قوسين", { "﴿ \($0) ﴾" }),
        ("بين خطين", { "━━ \($0) ━━" }),
        ("خط تحت الكلام", { $0.map { $0 == " " ? " " : "\($0)\u{0332}" }.joined() }),
        ("مشطوب", { $0.map { $0 == " " ? " " : "\($0)\u{0336}" }.joined() }),
        ("عريض", { map($0, 0x1D5D4, 0x1D5EE, 0x1D7EC) }),
        ("مائل", { map($0, 0x1D608, 0x1D622, nil) }),
        ("يدوي", { map($0, 0x1D4D0, 0x1D4EA, nil) }),
        ("مزدوج", { double($0) }),
        ("داخل دوائر", { circled($0) }),
        ("بلا تشكيل", { String(String.UnicodeScalarView($0.unicodeScalars.filter { !(0x64B...0x652).contains($0.value) && $0.value != 0x640 })) }),
    ]
    static func kashida(_ s: String, _ n: Int = 1) -> String {
        let nonJoin = Set("اأإآدذرزوؤةىءﻻ")
        let cs = Array(s)
        var out = ""
        for (i, c) in cs.enumerated() {
            out.append(c)
            guard i + 1 < cs.count, !nonJoin.contains(c), isArabic(String(c)), c.isLetter, isArabic(String(cs[i + 1])), cs[i + 1].isLetter, cs[i + 1] != "ء" else { continue }
            if c == "ل", "اأإآ".contains(cs[i + 1]) { continue }
            out += String(repeating: "ـ", count: n)
        }
        return out
    }
    private static func map(_ s: String, _ up: UInt32, _ low: UInt32, _ dig: UInt32?) -> String {
        var o = String.UnicodeScalarView()
        for u in s.unicodeScalars {
            switch u.value {
            case 65...90: o.append(Unicode.Scalar(up + u.value - 65)!)
            case 97...122: o.append(Unicode.Scalar(low + u.value - 97)!)
            case 48...57 where dig != nil: o.append(Unicode.Scalar(dig! + u.value - 48)!)
            default: o.append(u)
            }
        }
        return String(o)
    }
    private static func double(_ s: String) -> String {
        let odd: [Character: String] = ["C": "ℂ", "H": "ℍ", "N": "ℕ", "P": "ℙ", "Q": "ℚ", "R": "ℝ", "Z": "ℤ"]
        return s.map { odd[$0] ?? map(String($0), 0x1D538, 0x1D552, 0x1D7D8) }.joined()
    }
    private static func circled(_ s: String) -> String {
        s.unicodeScalars.map { u in
            switch u.value {
            case 65...90: return String(Unicode.Scalar(0x24B6 + u.value - 65)!)
            case 97...122: return String(Unicode.Scalar(0x24D0 + u.value - 97)!)
            case 49...57: return String(Unicode.Scalar(0x2460 + u.value - 49)!)
            case 48: return "⓪"
            default: return String(u)
            }
        }.joined()
    }

    // MARK: ذكاء الجهاز (إن كان متاحاً على الآيفون)
    static var smartAvailable: Bool {
        #if canImport(FoundationModels) && !targetEnvironment(simulator)
        if #available(iOS 26.0, *) { return SystemLanguageModel.default.isAvailable }
        #endif
        return false
    }
    static func smart(_ text: String, formal: Bool) async -> String? {
        #if canImport(FoundationModels) && !targetEnvironment(simulator)
        if #available(iOS 26.0, *) {
            let s = LanguageModelSession(instructions: "You correct text typed on a phone keyboard. Keep the same language, dialect and meaning. Fix spelling, grammar and punctuation\(formal ? " and make the tone formal and polite" : ""). Reply with the corrected text only.")
            if let r = try? await s.respond(to: text) {
                let t = r.content.trimmingCharacters(in: .whitespacesAndNewlines)
                return t.isEmpty || isArabic(t) != isArabic(text) ? nil : t
            }
        }
        #endif
        return nil
    }
}
