import Foundation

struct Lang: Codable {
    let id, name, short, space: String
    let rtl: Bool
    let rows: [String]
    let shift: [String]?
    let alts: [String: [String]]
    /// فيها حروف كبيرة وصغيرة
    var cased: Bool { shift == nil && !rtl }
    var hasShift: Bool { cased || shift != nil }
    var cols: Int { rows.map(\.scalarCount).max() ?? 10 }
    var locale: Locale { Locale(identifier: id) }

    func shifted(_ row: Int, _ col: Int) -> String {
        if let s = shift { return s[row].scalar(col) }
        return rows[row].scalar(col).uppercased(with: locale)
    }
}

extension String {
    var scalarCount: Int { unicodeScalars.count }
    func scalar(_ i: Int) -> String {
        let u = unicodeScalars
        guard i < u.count else { return "" }
        return String(u[u.index(u.startIndex, offsetBy: i)])
    }
    var u16: [UInt16] { Array(utf16) }
}

enum Res {
    private static let isKeyboard = Bundle.main.bundleURL.pathExtension == "appex"
    /// جزء الكيبورد داخل التطبيق. بعض برامج التوقيع تحذفه أو تغيّر اسمه
    private static let plugin: Bundle? = {
        guard let dir = Bundle.main.builtInPlugInsURL,
              let all = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { return nil }
        return all.first { $0.pathExtension == "appex" }.flatMap(Bundle.init(url:))
    }()
    static let keyboardMissing = !isKeyboard && plugin == nil
    /// القواميس والصور داخل الكيبورد فقط حتى لا تتكرر
    static let bundle: Bundle = isKeyboard ? .main : plugin ?? .main
    /// الملفات الصغيرة موجودة في التطبيق أيضاً حتى يفتح دائماً
    static func data(_ name: String, _ ext: String) -> Data {
        for b in [Bundle.main, bundle] {
            if let u = b.url(forResource: name, withExtension: ext), let d = try? Data(contentsOf: u) { return d }
        }
        return Data()
    }
}

enum Layouts {
    static let all: [Lang] = (try? JSONDecoder().decode([Lang].self, from: Res.data("layouts", "json"))) ?? []
    static let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
    static func get(_ id: String) -> Lang { byID[id] ?? all.first ?? basic }
    /// احتياط إذا تعذرت قراءة الملف
    private static let basic = Lang(id: "ar", name: "العربية", short: "ع", space: "العربية", rtl: true, rows: ["ضصثقفغعهخحج", "شسيبلاتنمكة", "ءظطذدزروى"], shift: nil, alts: [:])

    static let digits = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"]
    static let digitAlts: [String: [String]] = [
        "1": ["!", "¹", "½", "¼"], "2": ["@", "²", "⅔"], "3": ["#", "³", "¾"], "4": ["$", "⁴"], "5": ["%", "⁵"],
        "6": ["^", "⁶"], "7": ["&", "⁷"], "8": ["*", "⁸", "∞"], "9": ["(", "⁹"], "0": [")", "⁰", "°"],
    ]
    /// صفحتا الرموز؛ الصف الأول يتغير إذا كانت الأرقام ظاهرة فوق
    static func symbols(page: Int, rtl: Bool, numberRow: Bool) -> [[String]] {
        let extra = ["[", "]", "{", "}", "#", "%", "^", "*", "+", "="]
        let marks = rtl ? [".", "،", "؛", "؟", "!", "'", "ـ"] : [".", ",", ";", "?", "!", "'", "_"]
        if page == 0 {
            return [numberRow ? extra : digits, ["-", "/", ":", "(", ")", rtl ? "د.إ" : "$", "&", "@", "\"", rtl ? "«" : "“"], marks + (rtl ? ["»"] : [])]
        }
        return [numberRow ? ["✓", "✗", "★", "♥", "→", "←", "↑", "↓", "•", "°"] : extra,
                ["_", "\\", "|", "~", "<", ">", "€", "£", "¥", "﷼"],
                rtl ? ["َ", "ُ", "ِ", "ْ", "ّ", "ً", "ٌ", "ٍ"] : ["±", "×", "÷", "≈", "©", "®", "™"]]
    }
    static func punct(rtl: Bool) -> [String] { rtl ? ["،", "؟", "!", "؛", ":", "-", "@"] : [",", "?", "!", ";", ":", "-", "@", "'"] }
}
