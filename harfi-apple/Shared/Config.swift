import Foundation

struct Shortcut: Codable, Identifiable, Equatable {
    var id = UUID()
    var key = ""
    var text = ""
}

/// كل ما يضبطه المستخدم. ملف واحد يتبادله التطبيق والكيبورد، والأحدث يغلب.
struct Config: Codable, Equatable {
    var updated = Date.distantPast
    var langs = ["ar", "en"]
    // الكتابة
    var suggestions = true
    var autocorrect = true
    var strength = 2
    var predict = true
    var emojiSuggest = true
    var learn = true
    var autoCap = true
    var doubleSpace = true
    var spaceAfterPick = true
    var glide = true
    var mailHelp = true
    var emails: [String] = []   // الأحدث استعمالاً أولاً
    // المفاتيح
    var numberRow = true
    var hints = true
    var punctKey = true
    var emojiKey = true
    var atKey = false
    var globeKey = false
    var popups = true
    var haptic = true
    var sound = false
    var spaceCursor = true
    var deleteSwipe = true
    // الحافظة
    var clipboard = true
    var clipAuto = false
    // المظهر
    var look = 2   // إصدار الشكل: 2 = الشكل المعتمد في 1.1.0
    var theme = "gray"
    var followSystem = false
    var accent = "mint"
    var height = 1.0
    var letterSize = 1.0
    var corner = 0.62
    var gap = 0.5
    var keyShapes = true
    var bold = false
    var holdDelay = 0.35
    var oneHand = "off"
    // الرموز: لغة ← حرف ← رمز
    var symbols: [String: [String: String]] = ["ar": ["ح": "❤️"], "en": ["a": "❤️"]]
    var shortcuts: [Shortcut] = [
        Shortcut(key: "سل", text: "السلام عليكم ورحمة الله وبركاته"),
        Shortcut(key: "وع", text: "وعليكم السلام ورحمة الله وبركاته"),
        Shortcut(key: "جزا", text: "جزاك الله خير"),
    ]
    var replies: [String] = [
        "الله يعطيك العافية",
        "تمام، إن شاء الله",
        "أنا مشغول الآن، أكلمك بعد قليل",
        "وصلت، شكراً لك",
        "ممكن ترسل لي الموقع؟",
    ]

    init() {}

    /// رمز المفتاح. الأرقام مشتركة بين اللغات كلها لأنها نفس المفاتيح
    func symbol(_ lang: String, _ key: String) -> String {
        if let s = symbols[lang]?[key], !s.isEmpty { return s }
        guard Layouts.digits.contains(key) else { return "" }
        for l in langs + symbols.keys.sorted() { if let s = symbols[l]?[key], !s.isEmpty { return s } }
        return ""
    }
    mutating func setSymbol(_ lang: String, _ key: String, _ value: String) {
        let all = Layouts.digits.contains(key) ? Array(Set(langs + symbols.keys)) : [lang]
        for l in all { symbols[l, default: [:]][key] = value.isEmpty ? nil : value }
    }
    /// إيميلاتي: المحفوظة، ثم ما وضعته في الاختصارات والرموز والردود
    var knownMails: [String] {
        var out: [String] = []
        let extra = shortcuts.map(\.text) + symbols.keys.sorted().flatMap { l in symbols[l]!.sorted { $0.key < $1.key }.map(\.value) } + replies
        for m in emails + extra {
            let t = m.trimmingCharacters(in: .whitespacesAndNewlines)
            if t.contains("@"), TextOps.isMail(t), !out.contains(where: { $0.lowercased() == t.lowercased() }) { out.append(t) }
        }
        return out
    }

    /// يقبل ملفات النسخ الأقدم: أي قيمة ناقصة تأخذ الافتراضي
    static func decode(_ data: Data) -> Config? {
        guard let base = try? JSONEncoder().encode(Config()),
              var dict = (try? JSONSerialization.jsonObject(with: base)) as? [String: Any],
              let saved = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        for (k, v) in saved where !(v is NSNull) { dict[k] = v }
        if saved["look"] == nil { dict["accent"] = "mint"; dict["corner"] = 0.62 }   // من النسخ الأقدم إلى الشكل الجديد مرة واحدة
        guard let merged = try? JSONSerialization.data(withJSONObject: dict),
              var c = try? JSONDecoder().decode(Config.self, from: merged) else { return nil }
        c.langs = c.langs.filter { Layouts.byID[$0] != nil }
        if c.langs.isEmpty { c.langs = ["ar", "en"] }
        c.replies.removeAll { $0.isEmpty }
        return c
    }

    struct Toggle: Identifiable {
        let key: WritableKeyPath<Config, Bool>
        let title: String
        let detail: String
        let icon: String
        var id: String { title }
    }
    struct Group: Identifiable {
        let title: String
        let items: [Toggle]
        var id: String { title }
    }

    static let groups: [Group] = [
        Group(title: "فوق الحروف", items: [
            Toggle(key: \.numberRow, title: "صف الأرقام", detail: "أرقام ثابتة فوق الحروف دائماً", icon: "textformat.123"),
            Toggle(key: \.suggestions, title: "شريط الكلمات", detail: "كلمات مقترحة فوق الأرقام وأنت تكتب", icon: "text.word.spacing"),
            Toggle(key: \.predict, title: "توقّع الكلمة التالية", detail: "يقترح ما بعد كلمتك قبل أن تكتبه", icon: "arrow.forward.circle"),
            Toggle(key: \.emojiSuggest, title: "اقتراح الإيموجي", detail: "اكتب «مبروك» ويظهر 🎉", icon: "face.smiling"),
        ]),
        Group(title: "الكتابة الذكية", items: [
            Toggle(key: \.autocorrect, title: "التصحيح التلقائي", detail: "يصلح الخطأ عند المسافة، والحذف يرجّع كلمتك", icon: "checkmark.circle"),
            Toggle(key: \.learn, title: "تعلّم كلماتي", detail: "يحفظ أسماءك وعباراتك على جهازك فقط", icon: "brain"),
            Toggle(key: \.mailHelp, title: "إكمال الإيميل", detail: "يقترح إيميلاتك فوق، ويكمل لك ما بعد @", icon: "envelope"),
            Toggle(key: \.glide, title: "الكتابة بالسحب", detail: "مرّر إصبعك على الحروف دون رفعه", icon: "scribble"),
            Toggle(key: \.autoCap, title: "حرف كبير أول الجملة", detail: "للإنجليزي واللغات المشابهة", icon: "textformat"),
            Toggle(key: \.doubleSpace, title: "مسافتان تضعان نقطة", detail: "اضغط المسافة مرتين لنهاية الجملة", icon: "smallcircle.filled.circle"),
            Toggle(key: \.spaceAfterPick, title: "مسافة بعد الاقتراح", detail: "تُضاف وحدها عند اختيار كلمة", icon: "space"),
        ]),
        Group(title: "المفاتيح", items: [
            Toggle(key: \.hints, title: "إظهار رموزي تحت الحروف", detail: "الرمز يعمل بالضغطة الطويلة حتى لو أخفيته", icon: "heart.square"),
            Toggle(key: \.punctKey, title: "مفتاح النقطة", detail: "الضغطة الطويلة تعطي بقية العلامات", icon: "ellipsis.rectangle"),
            Toggle(key: \.emojiKey, title: "مفتاح الإيموجي", detail: "يظهر بجانب المسافة", icon: "face.smiling.inverse"),
            Toggle(key: \.atKey, title: "مفتاح @ تحت", detail: "يظهر بجانب المسافة، وتصغر المسافة قليلاً", icon: "at"),
            Toggle(key: \.globeKey, title: "مفتاح الكيبورد التالي", detail: "ينقلك لكيبورد آخر في الآيفون", icon: "globe"),
            Toggle(key: \.popups, title: "تكبير الحرف عند الضغط", detail: "يظهر الحرف فوق إصبعك", icon: "plus.magnifyingglass"),
            Toggle(key: \.haptic, title: "الاهتزاز", detail: "نبضة خفيفة مع كل ضغطة", icon: "iphone.radiowaves.left.and.right"),
            Toggle(key: \.sound, title: "صوت المفاتيح", detail: "نقرة خفيفة مع كل ضغطة", icon: "speaker.wave.2"),
        ]),
        Group(title: "الحركات", items: [
            Toggle(key: \.spaceCursor, title: "المسافة تحرّك المؤشر", detail: "اضغط مطولاً على المسافة ثم اسحب", icon: "cursorarrow.motionlines"),
            Toggle(key: \.deleteSwipe, title: "سحب الحذف", detail: "اسحب من مفتاح الحذف لمسح كلمات كاملة", icon: "delete.left"),
        ]),
        Group(title: "الحافظة", items: [
            Toggle(key: \.clipboard, title: "حفظ ما أنسخه", detail: "يبقى آخر 50 نصاً داخل الكيبورد", icon: "doc.on.clipboard"),
            Toggle(key: \.clipAuto, title: "الحفظ تلقائياً", detail: "يلتقط المنسوخ عند فتح الكيبورد، وقد يسألك الآيفون عن الإذن", icon: "arrow.down.doc"),
        ]),
    ]
}

struct ClipItem: Codable, Equatable {
    var text: String
    var date = Date()
    var pinned = false
}
struct ClipBox: Codable { var updated = Date.distantPast; var items: [ClipItem] = [] }

/// ما تعلمه الكيبورد: كلمات جديدة وأزواج كلمات
struct Learned: Codable {
    var updated = Date.distantPast
    var words: [String: [String: Int]] = [:]
    var pairs: [String: [String: [String: Int]]] = [:]
}
/// تقرير الكيبورد عن نفسه ليظهر في التطبيق
struct KeyboardReport: Codable { var date = Date(); var fullAccess = false; var configDate = Date.distantPast; var note = "" }
