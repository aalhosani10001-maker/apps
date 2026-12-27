import Foundation

/// تحليل المبالغ ورسائل البنوك — بلا واجهة، يُفحص وحده في tests/main.swift
enum Parse {
    struct Money: Equatable { var fils: Int, cur: String }
    struct Bank: Equatable {
        var money: Money?
        var merchant: String
        var last4: String?
    }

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

        let last4 = groups("(?:ending(?:\\s+(?:with|in))?|ends\\s+with|[x*•]{2,}|تنتهي\\s+بـ?|المنتهية\\s+بـ?|رقم|card(?:\\s+no\\.?)?)\\s*[:#]?\\s*[x*•]*([0-9]{4})(?![0-9])", s).first?[1]
        let money = amount(s, last4: last4)
        if money == nil && last4 == nil { return nil }

        var merchant = ""
        for g in groups("(?:\\bat|@|لدى|عند|(?<=\\s)في)\\s+(?![0-9]{1,2}[/:-][0-9])(.+?)(?=\\s+on\\s|\\s+dated|\\s+using|\\s+with\\s|\\s+from\\s|\\.\\s|\\.$|,|;|\\n|\\s+بتاريخ|\\s+يوم|\\s+avl|\\s+available|\\s+الرصيد|\\s+رصيد|$)", s) {
            let m = g[1].trimmingCharacters(in: .whitespacesAndNewlines)
            if !m.isEmpty { merchant = String(m.prefix(60)); break }
        }
        return Bank(money: money, merchant: merchant, last4: last4)
    }

    /// مبلغ العملية من نص الرسالة. لا يأخذ رقم البطاقة ولا الرصيد ولا التاريخ
    static func amount(_ s: String, last4: String?) -> Money? {
        let tokens = names.flatMap { n in n.1.map { ($0, n.0) } }.sorted { $0.0.count > $1.0.count }
        // حدود الكلمة: DH داخل كلمة أخرى ليست عملة
        let alt = "(?<![A-Za-z])(?:" + tokens.map { NSRegularExpression.escapedPattern(for: $0.0) }.joined(separator: "|") + ")(?![A-Za-z])"
        let num = "[0-9](?:[0-9.,]*[0-9])?", notDate = "(?![0-9]|\\s*[/:-]\\s*[0-9])"
        func pick(_ pattern: String, cur c: Int, num n: Int, prefix: Bool) -> Money? {
            for g in groups("(.{0,30}?)" + pattern, s) {
                let before = g[1].lowercased(), raw = g[n]
                if ["balance", "limit", "available", "avl", "رصيد", "الحد", "المتبقي", "المتاح"].contains(where: before.contains) { continue }
                // «45.00 درهم 12…»: العملة تابعة للرقم الذي قبلها
                if prefix, !groups("[0-9][.,][0-9]{2}\\s*$", g[1]).isEmpty { continue }
                if raw == last4 { continue }
                let cur = tokens.first { $0.0.uppercased() == g[c].uppercased() }?.1 ?? "AED"
                if let f = number(raw, cur: cur), f > 0 { return Money(fils: f, cur: cur) }
            }
            return nil
        }
        // العملة قبل الرقم أولاً، ثم الرقم قبل العملة
        return pick("(\(alt))[\\s:.]*(\(num))\(notDate)", cur: 2, num: 3, prefix: true)
            ?? pick("(?<![0-9.,])(\(num))\\s*(\(alt))", cur: 3, num: 2, prefix: false)
    }

    /// شكل الرسالة للتشخيص: كل رقم يصير 0
    static func shape(_ s: String) -> String { String(western(s).map { $0.isNumber ? "0" : $0 }) }

    /// مفتاح المتجر: أول كلمتين بلا أرقام ورموز، حتى يتطابق نفس المتجر بفروعه
    static func key(_ merchant: String) -> String {
        merchant.uppercased().components(separatedBy: CharacterSet.letters.inverted).filter { !$0.isEmpty }.prefix(2).joined(separator: " ")
    }
}
