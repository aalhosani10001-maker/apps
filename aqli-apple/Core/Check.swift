import Foundation

/// فحوص حسابية يجريها البرنامج بنفسه، فلا تعتمد على انتباه العقل
enum Check {
    private static let num = "[0-9]{1,3}(?:,[0-9]{3})+(?:\\.[0-9]+)?|[0-9]+(?:\\.[0-9]+)?"
    private static func all(_ p: String, _ s: String) -> [(String, NSRange)] {
        guard let r = try? NSRegularExpression(pattern: p) else { return [] }
        return r.matches(in: s, range: NSRange(s.startIndex..., in: s)).map { ((s as NSString).substring(with: $0.range), $0.range) }
    }
    /// آخر رقم في القطعة، مع «ألف» و«مليون»، بلا النسب والتواريخ
    private static func value(_ s: String) -> Double? {
        guard let (t, r) = all(num, s).last, let v = Double(t.replacingOccurrences(of: ",", with: "")) else { return nil }
        let after = Arabic.fold((s as NSString).substring(from: r.location + r.length)).trimmingCharacters(in: .whitespaces)
        if after.hasPrefix("%") || after.hasPrefix("٪") { return nil }
        return after.hasPrefix("الف") ? v * 1000 : after.hasPrefix("مليون") ? v * 1_000_000 : v
    }
    private static func show(_ v: Double) -> String { v == v.rounded() ? String(Int(v)) : String(format: "%.2f", v) }

    /// المجاميع التي لا تساوي بنودها
    static func sums(_ text: String) -> [String] {
        let lines = Arabic.digits(text).components(separatedBy: "\n"); var out: [String] = []
        for (i, l) in lines.enumerated() {
            guard let m = all("(المجموع|الإجمالي|الاجمالي|الإجمالى)", l).first else { continue }
            let ns = l as NSString, head = ns.substring(to: m.1.location), tail = ns.substring(from: m.1.location)
            let end = tail.range(of: "[.؛](\\s|$)", options: .regularExpression)?.lowerBound ?? tail.endIndex
            guard let total = value(String(tail[..<end])), total > 0 else { continue }
            let marked = head.replacingOccurrences(of: "[،؛:|]|,(?![0-9]{3})", with: "\n", options: .regularExpression)
            var items = marked.components(separatedBy: "\n").compactMap(value)
            if items.count < 2 {
                items = []; var k = i - 1
                while k >= 0 { // البنود في الأسطر التي قبله مباشرة
                    let x = lines[k].trimmingCharacters(in: CharacterSet(charactersIn: " |*")); k -= 1
                    if x.hasPrefix("#") || x.isEmpty { break }
                    if x.range(of: "^[\\s:|-]+$", options: .regularExpression) != nil { continue }
                    guard let v = value(x) else { break }
                    items.append(v)
                }
                items.reverse()
            }
            let s = items.reduce(0, +)
            if items.count >= 2, abs(s - total) > 0.01 * max(1, total) / 10, s / total > 0.4, s / total < 2.5 {
                let t = "المجموع المكتوب \(show(total))، ومجموع البنود الفعلي \(items.map(show).joined(separator: " + ")) = \(show(s)). الفرق \(show(abs(s - total)))."
                if !out.contains(t) { out.append(t) }
            }
        }
        return out
    }
    private static let months = ["يناير", "فبراير", "مارس", "ابريل", "مايو", "يونيو", "يوليو", "اغسطس", "سبتمبر", "اكتوبر", "نوفمبر", "ديسمبر"]
    /// مدة معلنة لا تتفق مع تاريخ البدء والانتهاء
    static func dates(_ text: String) -> [String] {
        let f = Arabic.fold(Arabic.digits(text)), cal = Calendar(identifier: .gregorian), one = "([0-9]{1,2}) (" + months.joined(separator: "|") + ") (20[0-9]{2})"
        func first(_ lead: String) -> Date? {
            guard let (m, _) = all("(?:" + lead + ")[^.\n]{0,40}?" + one, f).first, let (d, _) = all(one, m).last else { return nil }
            let p = d.split(separator: " ").map(String.init); guard p.count == 3, let mo = months.firstIndex(of: p[1]) else { return nil }
            return cal.date(from: DateComponents(year: Int(p[2]), month: mo + 1, day: Int(p[0])))
        }
        guard let (d, _) = all("مده المشروع[^0-9\n]{0,12}([0-9]{1,2}) (اشهر|شهر)", f).first, let n = all("[0-9]+", d).first.flatMap({ Int($0.0) }),
              let a = first("تبدا|يبدا|البدء|بدايه"), let b = first("ينتهي|تنتهي|الانتهاء|نهايه المشروع"), let e = cal.date(byAdding: .month, value: n, to: a), b > a else { return [] }
        return abs(b.timeIntervalSince(e)) > 10 * 86400 ? ["المدة المعلنة \(n) أشهر من \(Talk.today(a)) تنتهي في \(Talk.today(e))، بينما يذكر الملف الانتهاء في \(Talk.today(b))."] : []
    }
    static func run(_ text: String) -> [String] { sums(text) + dates(text) }

    /// الجملة الطويلة المكررة تُقرأ مرة واحدة
    static func once(_ text: String) -> (text: String, notes: [String]) {
        var n: [String: Int] = [:], out = ""
        for line in text.components(separatedBy: "\n") {
            var keep = ""
            for s in line.replacingOccurrences(of: "([.؟!]) +", with: "$1\u{1}", options: .regularExpression).components(separatedBy: "\u{1}") {
                let k = s.trimmingCharacters(in: .whitespaces)
                if k.count > 40, !k.contains("|") { n[k, default: 0] += 1; if n[k]! > 1 { continue } }
                keep += (keep.isEmpty ? "" : " ") + s
            }
            if keep.isEmpty && !line.trimmingCharacters(in: .whitespaces).isEmpty { continue }
            out += keep + "\n"
        }
        return (out.trimmingCharacters(in: .newlines), n.filter { $0.value > 2 }.map { "الجملة «\($0.key.prefix(70))…» مكررة \($0.value) مرات." }.sorted())
    }
    /// يحذف الأقسام الفارغة التي يتركها العقل عند صياغة جزء من ملف
    static func trim(_ s: String, first: Bool) -> String {
        var l = s.components(separatedBy: "\n").filter { x in
            let f = Arabic.fold(x); return !(x.contains("[") && (f.contains("لا يوجد") || f.contains("غير مذكور") || f.contains("لا توجد") || f.contains("لم يذكر")))
        }.map { !first && $0.hasPrefix("# ") ? "#" + $0 : $0 }
        func level(_ x: String) -> Int { let n = x.prefix { $0 == "#" }.count; return n > 0 && x.dropFirst(n).hasPrefix(" ") ? n : 0 }
        var i = l.count - 1, next = 0
        while i >= 0 {
            if l[i].trimmingCharacters(in: .whitespaces).isEmpty { i -= 1; continue }
            let v = level(l[i])
            if v > 1, next == 0 ? i == (l.lastIndex { !$0.trimmingCharacters(in: .whitespaces).isEmpty } ?? -1) : next > 0 && next <= v { l.remove(at: i) } else { next = v > 0 ? v : -1 }
            i -= 1
        }
        return l.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
