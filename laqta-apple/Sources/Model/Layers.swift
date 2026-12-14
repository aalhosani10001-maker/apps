import Foundation

/// طبقة فوق المشهد الرئيسي (فيديو أو صورة فوق فيديو) — مثل «التراكب» في برامج المونتاج
struct LayerClip: Codable, Identifiable, Equatable {
    var id = UUID()
    var fileName: String
    var isPhoto = false
    var sourceDuration: Double
    var start: Double = 0          // موضعها على الخط الزمني
    var srcStart: Double = 0       // القص من داخل الملف
    var srcEnd: Double
    var x = 0.5, y = 0.5           // المركز نسبةً للإطار
    var scale = 0.5                // العرض نسبةً لعرض الإطار
    var opacity = 1.0
    var volume: Float = 1
    var name = "طبقة"

    var duration: Double { max(0.1, srcEnd - srcStart) }
    var end: Double { start + duration }

    init(fileName: String, isPhoto: Bool, sourceDuration: Double, start: Double) {
        self.fileName = fileName; self.isPhoto = isPhoto; self.sourceDuration = sourceDuration
        self.start = start
        srcEnd = isPhoto ? min(sourceDuration, 5) : sourceDuration
        name = isPhoto ? "صورة" : "فيديو"
    }

    enum CodingKeys: String, CodingKey { case id, fileName, isPhoto, sourceDuration, start, srcStart, srcEnd, x, y, scale, opacity, volume, name }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.v(.id, UUID()); fileName = c.v(.fileName, ""); isPhoto = c.v(.isPhoto, false)
        sourceDuration = c.v(.sourceDuration, 1); start = c.v(.start, 0); srcStart = c.v(.srcStart, 0)
        srcEnd = c.v(.srcEnd, sourceDuration); x = c.v(.x, 0.5); y = c.v(.y, 0.5); scale = c.v(.scale, 0.5)
        opacity = c.v(.opacity, 1); volume = c.v(.volume, 1); name = c.v(.name, "طبقة")
    }
}
