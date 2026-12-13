import Foundation

/// تعديل الألوان والفلتر لكل مقطع
struct ColorAdjust: Codable, Equatable {
    var brightness = 0.0   // -1 … 1
    var contrast = 0.0     // -1 … 1
    var saturation = 0.0   // -1 … 1
    var warmth = 0.0       // -1 … 1
    var vignette = 0.0     // 0 … 1
    var filter = ""        // اسم فلتر من ColorFilter أو فارغ
    var intensity = 1.0    // قوة الفلتر 0 … 1
    var sharpen = 0.0      // الحدّة 0 … 1
    var denoise = 0.0      // تنقية التشويش 0 … 1

    init() {}
    var isIdentity: Bool { self == ColorAdjust() }

    enum CodingKeys: String, CodingKey { case brightness, contrast, saturation, warmth, vignette, filter, intensity, sharpen, denoise }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        brightness = c.v(.brightness, 0); contrast = c.v(.contrast, 0); saturation = c.v(.saturation, 0)
        warmth = c.v(.warmth, 0); vignette = c.v(.vignette, 0); filter = c.v(.filter, ""); intensity = c.v(.intensity, 1)
        sharpen = c.v(.sharpen, 0); denoise = c.v(.denoise, 0)
    }
}

/// الفلاتر الجاهزة (من فلاتر النظام المدمجة)
struct ColorFilter: Identifiable {
    let id: String      // اسم فلتر النظام
    let title: String
    static let all: [ColorFilter] = [
        ColorFilter(id: "", title: "بدون"),
        ColorFilter(id: "CIPhotoEffectChrome", title: "زاهي"),
        ColorFilter(id: "CIPhotoEffectInstant", title: "فوري"),
        ColorFilter(id: "CIPhotoEffectProcess", title: "بارد"),
        ColorFilter(id: "CIPhotoEffectTransfer", title: "دافئ"),
        ColorFilter(id: "CIPhotoEffectFade", title: "باهت"),
        ColorFilter(id: "CISepiaTone", title: "قديم"),
        ColorFilter(id: "CIPhotoEffectMono", title: "رمادي"),
        ColorFilter(id: "CIPhotoEffectTonal", title: "ناعم"),
        ColorFilter(id: "CIPhotoEffectNoir", title: "أسود وأبيض"),
    ]
}

enum TransitionKind: String, Codable, CaseIterable, Identifiable {
    case none, fade, black, white, slideLeft, slideRight, slideUp, zoom, wipe, blur
    var id: String { rawValue }
    var title: String {
        switch self {
        case .none: return "بدون"
        case .fade: return "تلاشي"
        case .black: return "عبر الأسود"
        case .white: return "وميض أبيض"
        case .slideLeft: return "انزلاق لليسار"
        case .slideRight: return "انزلاق لليمين"
        case .slideUp: return "انزلاق للأعلى"
        case .zoom: return "تكبير"
        case .wipe: return "مسح"
        case .blur: return "ضبابي"
        }
    }
    var icon: String {
        switch self {
        case .none: return "nosign"
        case .fade: return "circle.lefthalf.filled"
        case .black: return "moon.fill"
        case .white: return "sun.max.fill"
        case .slideLeft: return "arrow.left.square"
        case .slideRight: return "arrow.right.square"
        case .slideUp: return "arrow.up.square"
        case .zoom: return "plus.magnifyingglass"
        case .wipe: return "rectangle.lefthalf.inset.filled"
        case .blur: return "drop.fill"
        }
    }
}

struct Transition: Codable, Equatable {
    var kind: TransitionKind = .none
    var duration = 0.5
    init() {}
    enum CodingKeys: String, CodingKey { case kind, duration }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = c.v(.kind, TransitionKind.none); duration = c.v(.duration, 0.5)
    }
}

enum TextStyleKind: String, Codable, CaseIterable, Identifiable {
    case shadow, box, outline, plain
    var id: String { rawValue }
    var title: String {
        switch self {
        case .shadow: return "ظل"
        case .box: return "خلفية"
        case .outline: return "إطار"
        case .plain: return "بسيط"
        }
    }
}

/// خلفية الإطار عندما لا يملأ المقطع الشاشة
enum BackgroundKind: String, Codable, CaseIterable, Identifiable {
    case black, blur, color
    var id: String { rawValue }
    var title: String {
        switch self {
        case .black: return "أسود"
        case .blur: return "ضبابية"
        case .color: return "لون"
        }
    }
}

/// حركة ظهور النص والملصق
enum OverlayAnim: String, Codable, CaseIterable, Identifiable {
    case none, fade, slideUp, zoom
    var id: String { rawValue }
    var title: String {
        switch self {
        case .none: return "بدون"
        case .fade: return "تلاشي"
        case .slideUp: return "صعود"
        case .zoom: return "تكبير"
        }
    }
}

/// الخطوط العربية المضمّنة
struct FontChoice: Identifiable {
    let id: String
    let title: String
    let regular: String
    let bold: String
    static let all: [FontChoice] = [
        FontChoice(id: "", title: "النظام", regular: "", bold: ""),
        FontChoice(id: "almarai", title: "المراعي", regular: "Almarai-Regular", bold: "Almarai-ExtraBold"),
        FontChoice(id: "tajawal", title: "تجوّل", regular: "Tajawal-Medium", bold: "Tajawal-Black"),
        FontChoice(id: "cairo", title: "القاهرة", regular: "Cairo-Regular", bold: "Cairo-Regular"),
        FontChoice(id: "amiri", title: "أميري", regular: "Amiri-Regular", bold: "Amiri-Bold"),
        FontChoice(id: "kufi", title: "كوفي", regular: "ReemKufi", bold: "ReemKufi"),
        FontChoice(id: "lalezar", title: "لاله‌زار", regular: "Lalezar-Regular", bold: "Lalezar-Regular"),
    ]
    static func find(_ id: String) -> FontChoice { all.first { $0.id == id } ?? all[0] }
}

/// صورة (شعار أو ملصق) فوق الفيديو
struct StickerItem: Codable, Identifiable, Equatable {
    var id = UUID()
    var fileName: String
    var aspect: Double          // الارتفاع ÷ العرض
    var start = 0.0
    var duration = 3.0
    var x = 0.82
    var y = 0.1
    var width = 0.22            // نسبة من عرض الإطار
    var opacity = 1.0
    var anim: OverlayAnim = .fade

    init(fileName: String, aspect: Double) { self.fileName = fileName; self.aspect = aspect }
    var end: Double { start + duration }

    enum CodingKeys: String, CodingKey { case id, fileName, aspect, start, duration, x, y, width, opacity, anim }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        fileName = try c.decode(String.self, forKey: .fileName)
        id = c.v(.id, UUID()); aspect = c.v(.aspect, 1); start = c.v(.start, 0); duration = c.v(.duration, 3)
        x = c.v(.x, 0.82); y = c.v(.y, 0.1); width = c.v(.width, 0.22); opacity = c.v(.opacity, 1)
        anim = c.v(.anim, OverlayAnim.fade)
    }
}

/// نص فوق الفيديو
struct TextItem: Codable, Identifiable, Equatable {
    var id = UUID()
    var text = "اكتب هنا"
    var start = 0.0
    var duration = 3.0
    var x = 0.5          // مركز النص (0 يسار، 1 يمين)
    var y = 0.78         // (0 أعلى، 1 أسفل)
    var size = 0.07      // نسبة من الضلع القصير
    var colorHex = "FFFFFF"
    var style: TextStyleKind = .shadow
    var bold = true
    var fade = true
    var font = "almarai"
    var anim: OverlayAnim = .fade
    var caption = false   // سطر ترجمة مستخرج من الكلام

    init() {}
    var end: Double { start + duration }

    enum CodingKeys: String, CodingKey { case id, text, start, duration, x, y, size, colorHex, style, bold, fade, font, anim, caption }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.v(.id, UUID()); text = c.v(.text, ""); start = c.v(.start, 0); duration = c.v(.duration, 3)
        x = c.v(.x, 0.5); y = c.v(.y, 0.78); size = c.v(.size, 0.07); colorHex = c.v(.colorHex, "FFFFFF")
        style = c.v(.style, TextStyleKind.shadow); bold = c.v(.bold, true); fade = c.v(.fade, true)
        font = c.v(.font, ""); anim = c.v(.anim, fade ? OverlayAnim.fade : OverlayAnim.none)
        caption = c.v(.caption, false)
    }
}

/// موسيقى أو صوت مستقل على الخط الزمني
struct AudioItem: Codable, Identifiable, Equatable {
    var id = UUID()
    var fileName: String
    var name: String
    var sourceDuration: Double
    var start = 0.0          // بدايته على الخط الزمني
    var sourceStart = 0.0
    var sourceEnd: Double
    var volume: Float = 1
    var fadeIn = 0.0
    var fadeOut = 0.0
    var originalFile: String?   // قبل تحسين الصوت

    init(fileName: String, name: String, sourceDuration: Double) {
        self.fileName = fileName
        self.name = name
        self.sourceDuration = sourceDuration
        sourceEnd = sourceDuration
    }

    var duration: Double { max(0, sourceEnd - sourceStart) }
    var end: Double { start + duration }

    enum CodingKeys: String, CodingKey { case id, fileName, name, sourceDuration, start, sourceStart, sourceEnd, volume, fadeIn, fadeOut, originalFile }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        fileName = try c.decode(String.self, forKey: .fileName)
        id = c.v(.id, UUID()); name = c.v(.name, "صوت"); sourceDuration = c.v(.sourceDuration, 0)
        start = c.v(.start, 0); sourceStart = c.v(.sourceStart, 0); sourceEnd = c.v(.sourceEnd, sourceDuration)
        volume = c.v(.volume, 1); fadeIn = c.v(.fadeIn, 0); fadeOut = c.v(.fadeOut, 0)
        originalFile = c.v(.originalFile, nil as String?)
    }
}
