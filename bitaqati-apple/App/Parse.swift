import Foundation

/// تحليل المبالغ ورسائل البنوك — بلا واجهة، يُفحص وحده في tests/main.swift
enum Parse {
    struct Money: Equatable { var fils: Int, cur: String }
    struct Bank: Equatable { var money: Money, merchant: String, last4: String? }

    static let names: [(String, [String])] = [
        ("AED", ["AED", "د.إ", "DHS", "DH", "درهم", "\u{20C3}"]),
        ("SAR", ["SAR", "ر.س", "ريال سعودي"]), ("QAR", ["QAR", "ر.ق"]), ("OMR", ["OMR", "ر.ع"]),
        ("BHD", ["BHD", "د.ب"]), ("KWD", ["KWD", "د.ك"]), ("USD", ["USD", "US$", "$"]), ("EUR", ["EUR", "€"]),
        ("GBP", ["GBP", "£"]), ("TRY", ["TRY", "₺"]), ("EGP", ["EGP", "ج.م"]), ("INR", ["INR", "₹"]),
        ("THB", ["THB"]), ("JPY", ["JPY", "¥"]), ("CHF", ["CHF"]), ("MYR", ["MYR"]),
    ]
    /// العملات المربوطة بالدولار فقط: سعرها ثابت، فالتحويل تقريبي وآمن. غيرها يُسأل عنه
    static let pegged: [String: Double] = ["AED": 1, "USD": 3.6725, "SAR": 0.9793, "QAR": 1.0089, "OMR": 9.5517, "BHD": 9.7673]
    private static let threeDecimals: Set<String> = ["OMR", "BHD", "KWD"]

    static func western(_ s: String) -> String {
        var o = ""
        for u in s.unicodeScalars {
            switch u.value {
            case 0x660...0x669: o.unicodeScalars.append(UnicodeScalar(u.value - 0x660 + 48)!)
            case 0x6F0...0x6F9: o.unicodeScalars.append(UnicodeScalar(u.value - 0x6F0 + 48)!)
            case 0x66B: o += "."
            case 0x66C: o += ","
            case 0x200E, 0x200F, 0x202A...0x202E, 0x2066...0x2069, 0x61C: break
            case 0xA0, 0x202F: o += " "
            default: o.unicodeScalars.append(u)
            }
        }
        return o
    }

    static func groups(_ pattern: String, _ s: String) -> [[String]] {
        guard let r = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        let n = s as NSString
        return r.matches(in: s, range: NSRange(location: 0, length: n.length)).map { m in
            (0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : n.substring(with: m.range(at: $0)) }
        }
    }

    static func number(_ raw: String, cur: String) -> Int? {
        let s = raw.trimmingCharacters(in: CharacterSet(charactersIn: "., "))
        guard !s.isEmpty else { return nil }
        var whole = s, frac = ""
        if let i = s.lastIndex(where: { $0 == "." || $0 == "," }) {
            let tail = String(s[s.index(after: i)...])
            let single = s.filter { $0 == "." || $0 == "," }.count == 1
            if tail.count <= 2 || (tail.count == 3 && s[i] == "." && (threeDecimals.contains(cur) || !single)) {
                whole = String(s[..<i]); frac = tail
            }
        }
        guard let w = Int(whole.filter(\.isNumber).isEmpty ? "0" : whole.filter(\.isNumber)), w < 100_000_000 else { return nil }
        let f = Double("0." + (frac.isEmpty ? "0" : frac)) ?? 0
        return w * 100 + Int((f * 100).rounded())
    }

    /// «‏AED 1,234.50» أو «25.5» أو «١٢٫٥٠ د.إ»
    static func money(_ text: String?) -> Money? {
        guard let text else { return nil }
        let s = western(text)
        guard let g = groups("[0-9][0-9.,]*", s).first else { return nil }
        let up = s.uppercased()
        let cur = names.first { $0.1.contains { up.contains($0) } }?.0 ?? "AED"
        guard let f = number(g[0], cur: cur), f > 0 else { return nil }
        return Money(fils: f, cur: cur)
    }

    /// رسالة بنك عن عملية شراء. يرجع فارغاً لرموز التحقق والمرفوضة والإيداعات
    static func bank(_ text: String) -> Bank? {
        let s = western(text).replacingOccurrences(of: "\n", with: " \n ")
        let low = s.lowercased()
        let no = ["otp", "one time pass", "one-time pass", "verification code", "do not share", "declined", "not successful", "unsuccessful", "insufficient",
                  "refund", "reversed", "credited", "has been received", "payment received", "statement", "minimum due", "minimum payment",
                  "رمز التحقق", "رمز المرور", "الرمز السري", "رفض", "مرفوض", "لم تتم", "استرداد", "إيداع", "ايداع", "كشف حساب", "الحد الأدنى"]
        if no.contains(where: low.contains) { return nil }
        let yes = ["purchase", "spent", "used", "transaction", "txn", "charged", "debited", "paid", "شراء", "خصم", "عملية", "دفع", "استخدام", "استخدمت"]
        guard yes.contains(where: low.contains) else { return nil }

        let tokens = names.flatMap { n in n.1.map { ($0, n.0) } }.sorted { $0.0.count > $1.0.count }
        let alt = tokens.map { NSRegularExpression.escapedPattern(for: $0.0) }.joined(separator: "|")
        let pat = "(.{0,30}?)(?:(\(alt))\\s*([0-9][0-9.,]*)|([0-9][0-9.,]*)\\s*(\(alt)))"
        var found: Money?
        for g in groups(pat, s) {
            let before = g[1].lowercased()
            if ["balance", "limit", "available", "avl", "رصيد", "الحد", "المتبقي", "المتاح"].contains(where: before.contains) { continue }
            let tok = (g[2].isEmpty ? g[5] : g[2]).uppercased()
            let cur = tokens.first { $0.0.uppercased() == tok }?.1 ?? "AED"
            if let f = number(g[3].isEmpty ? g[4] : g[3], cur: cur), f > 0 { found = Money(fils: f, cur: cur); break }
        }
        guard let money = found else { return nil }

        let last4 = groups("(?:ending(?:\\s+(?:with|in))?|ends\\s+with|[x*•]{2,}|تنتهي\\s+بـ?|المنتهية\\s+بـ?|رقم)\\s*[:#]?\\s*[x*•]*([0-9]{4})(?![0-9])", s).first?[1]
        var merchant = ""
        for g in groups("(?:\\bat|@|لدى|عند|(?<=\\s)في)\\s+(?![0-9]{1,2}[/:-][0-9])(.+?)(?=\\s+on\\s|\\s+dated|\\s+using|\\s+with\\s|\\s+from\\s|\\.\\s|\\.$|,|;|\\n|\\s+بتاريخ|\\s+يوم|\\s+avl|\\s+available|\\s+الرصيد|\\s+رصيد|$)", s) {
            let m = g[1].trimmingCharacters(in: .whitespacesAndNewlines)
            if !m.isEmpty { merchant = String(m.prefix(60)); break }
        }
        return Bank(money: money, merchant: merchant, last4: last4)
    }

    /// مفتاح المتجر: أول كلمتين بلا أرقام ورموز، حتى يتطابق نفس المتجر بفروعه
    static func key(_ merchant: String) -> String {
        merchant.uppercased().components(separatedBy: CharacterSet.letters.inverted).filter { !$0.isEmpty }.prefix(2).joined(separator: " ")
    }
}
