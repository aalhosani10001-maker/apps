import Foundation
import CoreGraphics

/// مقاس الفيديو النهائي.
enum AspectRatio: String, Codable, CaseIterable, Identifiable {
    case original, portrait, square, fourFive, landscape
    var id: String { rawValue }

    var title: String {
        switch self {
        case .original: return "الأصلي"
        case .portrait: return "عمودي ٩:١٦"
        case .square: return "مربع ١:١"
        case .fourFive: return "منشور ٤:٥"
        case .landscape: return "أفقي ١٦:٩"
        }
    }

    var icon: String {
        switch self {
        case .original: return "rectangle.dashed"
        case .portrait: return "rectangle.portrait"
        case .square: return "square"
        case .fourFive: return "rectangle.portrait"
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

/// مقطع على الخط الزمني: جزء من ملف فيديو داخل مجلد المشروع.
struct Clip: Codable, Identifiable, Equatable {
    var id: UUID
    var fileName: String
    var sourceDuration: Double
    var start: Double
    var end: Double
    var speed: Double
    var volume: Float
    var fill: Bool

    init(fileName: String, sourceDuration: Double) {
        id = UUID()
        self.fileName = fileName
        self.sourceDuration = sourceDuration
        start = 0
        end = sourceDuration
        speed = 1
        volume = 1
        fill = false
    }

    /// المدة على الخط الزمني بعد السرعة
    var duration: Double { max(0, end - start) / speed }

    func copyWithNewID() -> Clip { var c = self; c.id = UUID(); return c }

    enum CodingKeys: String, CodingKey {
        case id, fileName, sourceDuration, start, end, speed, volume, fill
    }

    // قراءة متسامحة: أي حقل جديد في النسخ القادمة لا يكسر المشاريع القديمة
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        fileName = try c.decode(String.self, forKey: .fileName)
        sourceDuration = try c.decodeIfPresent(Double.self, forKey: .sourceDuration) ?? 0
        start = try c.decodeIfPresent(Double.self, forKey: .start) ?? 0
        end = try c.decodeIfPresent(Double.self, forKey: .end) ?? sourceDuration
        speed = try c.decodeIfPresent(Double.self, forKey: .speed) ?? 1
        volume = try c.decodeIfPresent(Float.self, forKey: .volume) ?? 1
        fill = try c.decodeIfPresent(Bool.self, forKey: .fill) ?? false
    }
}

struct Project: Codable, Identifiable, Equatable {
    var id: UUID
    var name: String
    var created: Date
    var modified: Date
    var aspect: AspectRatio
    var clips: [Clip]

    init(name: String) {
        id = UUID()
        self.name = name
        created = Date()
        modified = Date()
        aspect = .original
        clips = []
    }

    enum CodingKeys: String, CodingKey { case id, name, created, modified, aspect, clips }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "مشروع"
        created = try c.decodeIfPresent(Date.self, forKey: .created) ?? Date()
        modified = try c.decodeIfPresent(Date.self, forKey: .modified) ?? Date()
        aspect = (try? c.decodeIfPresent(AspectRatio.self, forKey: .aspect)) ?? .original
        clips = try c.decodeIfPresent([Clip].self, forKey: .clips) ?? []
    }

    var duration: Double { clips.reduce(0) { $0 + $1.duration } }

    /// بداية كل مقطع على الخط الزمني
    var starts: [Double] {
        var acc = 0.0
        return clips.map { c in defer { acc += c.duration }; return acc }
    }

    /// أي مقطع تحت الوقت المحدد، وموضع الوقت داخله
    func locate(_ t: Double) -> (index: Int, local: Double)? {
        guard !clips.isEmpty else { return nil }
        var acc = 0.0
        for (i, c) in clips.enumerated() {
            if t < acc + c.duration || i == clips.count - 1 {
                return (i, min(max(0, t - acc), c.duration))
            }
            acc += c.duration
        }
        return nil
    }
}
