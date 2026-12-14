import Foundation
import CoreGraphics

extension KeyedDecodingContainer {
    /// قراءة متسامحة: أي حقل ناقص يأخذ قيمته الافتراضية (حتى لا تنكسر المشاريع القديمة)
    func v<T: Decodable>(_ key: Key, _ fallback: T) -> T {
        ((try? decodeIfPresent(T.self, forKey: key)) ?? nil) ?? fallback
    }
}

/// مقاس الفيديو النهائي.
enum AspectRatio: String, Codable, CaseIterable, Identifiable {
    case original, portrait, square, fourFive, landscape
    var id: String { rawValue }

    var title: String {
        switch self {
        case .original: return "الأصلي"
        case .portrait: return "عمودي 9:16"
        case .square: return "مربع 1:1"
        case .fourFive: return "منشور 4:5"
        case .landscape: return "أفقي 16:9"
        }
    }

    var icon: String {
        switch self {
        case .original: return "rectangle.dashed"
        case .portrait, .fourFive: return "rectangle.portrait"
        case .square: return "square"
        case .landscape: return "rectangle"
        }
    }

    /// العرض ÷ الارتفاع
    func ratio(original: CGFloat) -> CGFloat {
        switch self {
        case .original: return original
        case .portrait: return 9.0 / 16.0
        case .square: return 1
        case .fourFive: return 4.0 / 5.0
        case .landscape: return 16.0 / 9.0
        }
    }
}

/// مقطع على الخط الزمني: جزء من ملف فيديو (أو صورة محوّلة لفيديو) داخل مجلد المشروع.
struct Clip: Codable, Identifiable, Equatable {
    var id = UUID()
    var fileName: String
    var sourceDuration: Double
    var start: Double = 0
    var end: Double
    var speed: Double = 1
    var volume: Float = 1
    var fill = false
    var isPhoto = false
    var color = ColorAdjust()
    /// الانتقال إلى المقطع التالي
    var transition = Transition()
    // تعديل الإطار
    var rotation = 0          // أرباع دورة مع عقارب الساعة
    var flip = false
    var zoom = 1.0            // 1 … 3
    var offsetX = 0.0         // -1 … 1
    var offsetY = 0.0
    var kenBurns = false      // تقريب تدريجي (حركة) طوال المقطع
    // الذكاء
    var audioFile: String?    // صوت محسّن بديل عن صوت الملف
    var originalFile: String? // الملف الأصلي قبل رفع الدقة
    var bokeh = 0.0           // ضبابية الخلفية حول الأشخاص (٠ إيقاف … ١ قوية)
    var track = false         // تتبع الوجه داخل الإطار
    var trackX: [Double] = [] // مركز الوجه (٠…١) كل trackStep ثانية من بداية الملف
    var trackY: [Double] = []
    var trackStep = 0.25

    init(fileName: String, sourceDuration: Double, isPhoto: Bool = false) {
        self.fileName = fileName
        self.sourceDuration = sourceDuration
        self.isPhoto = isPhoto
        end = isPhoto ? min(3, sourceDuration) : sourceDuration
    }

    /// المدة على الخط الزمني بعد السرعة
    var duration: Double { max(0, end - start) / speed }

    func copyWithNewID() -> Clip { var c = self; c.id = UUID(); return c }

    enum CodingKeys: String, CodingKey {
        case id, fileName, sourceDuration, start, end, speed, volume, fill, isPhoto, color, transition
        case rotation, flip, zoom, offsetX, offsetY, kenBurns
        case audioFile, originalFile, bokeh, track, trackX, trackY, trackStep
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        fileName = try c.decode(String.self, forKey: .fileName)
        id = c.v(.id, UUID())
        sourceDuration = c.v(.sourceDuration, 0)
        start = c.v(.start, 0)
        end = c.v(.end, sourceDuration)
        speed = c.v(.speed, 1)
        volume = c.v(.volume, 1)
        fill = c.v(.fill, false)
        isPhoto = c.v(.isPhoto, false)
        color = c.v(.color, ColorAdjust())
        transition = c.v(.transition, Transition())
        rotation = c.v(.rotation, 0); flip = c.v(.flip, false); zoom = c.v(.zoom, 1)
        offsetX = c.v(.offsetX, 0); offsetY = c.v(.offsetY, 0); kenBurns = c.v(.kenBurns, false)
        audioFile = c.v(.audioFile, nil as String?); originalFile = c.v(.originalFile, nil as String?)
        bokeh = c.v(.bokeh, 0); track = c.v(.track, false)
        trackX = c.v(.trackX, []); trackY = c.v(.trackY, []); trackStep = c.v(.trackStep, 0.25)
    }

    var hasAI: Bool { audioFile != nil || originalFile != nil || bokeh > 0 || track }

    var hasFrameEdit: Bool { rotation % 4 != 0 || flip || abs(zoom - 1) > 0.001 || offsetX != 0 || offsetY != 0 || kenBurns }
}

/// موضع مقطع على الخط الزمني بعد حساب الانتقالات المتداخلة
struct Placement {
    let start: Double
    let duration: Double
    /// مدة الانتقال إلى المقطع التالي (تداخل)
    let transOut: Double
    var end: Double { start + duration }
}

struct Project: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var created = Date()
    var modified = Date()
    var aspect: AspectRatio = .original
    var clips: [Clip] = []
    var texts: [TextItem] = []
    var audios: [AudioItem] = []
    var stickers: [StickerItem] = []
    var background: BackgroundKind = .black
    var backgroundHex = "1C1C1E"
    /// النص المستخرج من الكلام (مصدر ملف الترجمة)
    var captions: [CaptionLine] = []
    /// طبقات فوق المشهد الرئيسي
    var layers: [LayerClip] = []

    init(name: String) { self.name = name }

    enum CodingKeys: String, CodingKey { case id, name, created, modified, aspect, clips, texts, audios, stickers, background, backgroundHex, captions, layers }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.v(.id, UUID())
        name = c.v(.name, "مشروع")
        created = c.v(.created, Date())
        modified = c.v(.modified, Date())
        aspect = c.v(.aspect, AspectRatio.original)
        clips = c.v(.clips, [])
        texts = c.v(.texts, [])
        audios = c.v(.audios, [])
        stickers = c.v(.stickers, [])
        background = c.v(.background, BackgroundKind.black)
        backgroundHex = c.v(.backgroundHex, "1C1C1E")
        captions = c.v(.captions, [])
        layers = c.v(.layers, [])
    }

    /// مواضع المقاطع مع الانتقالات: كل انتقال يُدخل بداية المقطع التالي داخل نهاية الحالي
    var placements: [Placement] {
        var out: [Placement] = []
        var t = 0.0
        for (i, c) in clips.enumerated() {
            var d = 0.0
            if i < clips.count - 1, c.transition.kind != .none {
                d = max(0, min(c.transition.duration, c.duration / 2, clips[i + 1].duration / 2))
            }
            out.append(Placement(start: t, duration: c.duration, transOut: d))
            t += c.duration - d
        }
        return out
    }

    var duration: Double { placements.last?.end ?? 0 }
    var starts: [Double] { placements.map(\.start) }

    /// أي مقطع تحت الوقت المحدد، وموضع الوقت داخله
    func locate(_ t: Double) -> (index: Int, local: Double)? {
        let ps = placements
        guard !ps.isEmpty else { return nil }
        for (i, p) in ps.enumerated() {
            if t < p.end - p.transOut || i == ps.count - 1 {
                return (i, min(max(0, t - p.start), p.duration))
            }
        }
        return nil
    }
}
