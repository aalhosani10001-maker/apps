import Foundation

/// مولّد عشوائي ثابت البذرة: نفس البذرة = نفس المقطوعة
struct SeededRNG: RandomNumberGenerator {
    var state: UInt64
    init(_ seed: UInt64) { state = seed &* 0x2545F4914F6CDD1D &+ 0x9E3779B97F4A7C15 }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
    mutating func unit() -> Double { Double(next() >> 11) / Double(UInt64(1) << 53) }
    mutating func range(_ a: Double, _ b: Double) -> Double { a + (b - a) * unit() }
    mutating func chance(_ p: Double) -> Bool { unit() < p }
    mutating func int(_ n: Int) -> Int { Int(next() % UInt64(max(1, n))) }
    mutating func pick<T>(_ a: [T]) -> T { a[int(a.count)] }
    /// ضجيج أبيض بين -1 و 1
    mutating func noise() -> Float { Float(Int32(truncatingIfNeeded: next() >> 32)) / 2147483648 }
}

/// نوع الموسيقى
enum MusicMood: String, CaseIterable, Identifiable, Sendable {
    case inspiring, calm, cinematic, happy, corporate, gulf, romantic, sad, kids, sport
    var id: String { rawValue }

    var title: String {
        switch self {
        case .inspiring: return "ملهمة"
        case .calm: return "هادئة"
        case .cinematic: return "سينمائية"
        case .happy: return "مرحة"
        case .corporate: return "إعلانية"
        case .gulf: return "عربية"
        case .romantic: return "دافئة"
        case .sad: return "مؤثرة"
        case .kids: return "أطفال"
        case .sport: return "حماسية"
        }
    }

    var icon: String {
        switch self {
        case .inspiring: return "sunrise.fill"
        case .calm: return "leaf.fill"
        case .cinematic: return "film.fill"
        case .happy: return "sun.max.fill"
        case .corporate: return "briefcase.fill"
        case .gulf: return "moon.stars.fill"
        case .romantic: return "heart.fill"
        case .sad: return "cloud.rain.fill"
        case .kids: return "star.fill"
        case .sport: return "bolt.fill"
        }
    }

    /// كلمات الوصف ← نوع الموسيقى (أول تطابق يفوز)
    static func detect(_ text: String) -> MusicMood? {
        let t = text.lowercased()
        let table: [(MusicMood, [String])] = [
            (.gulf, ["عرب", "خليج", "تراث", "شعب", "عود", "رمضان", "عيد", "وطني", "امارات", "إمارات", "صحراء", "مقام", "arab", "oud"]),
            (.kids, ["طفل", "أطفال", "اطفال", "صغار", "كرتون", "روضة", "kid", "child"]),
            (.sport, ["رياض", "حماس", "سرعة", "سريع", "طاقة", "تحدي", "جيم", "نادي", "sport", "energy", "gym"]),
            (.cinematic, ["سينما", "ملحم", "فيلم", "درام", "غموض", "تشويق", "عظمة", "cinema", "epic", "trailer"]),
            (.sad, ["حزن", "حزين", "مؤثر", "دموع", "فقد", "وداع", "ذكرى", "sad"]),
            (.happy, ["فرح", "مرح", "سعيد", "سعادة", "احتفال", "ممتع", "صيف", "happy", "fun"]),
            (.corporate, ["اعلان", "إعلان", "شرك", "مؤسس", "تقني", "منتج", "تسويق", "عرض", "corporate", "tech"]),
            (.romantic, ["دافئ", "حب", "عائل", "أسرة", "اسرة", "زواج", "عرس", "أم", "love", "family"]),
            (.inspiring, ["ملهم", "إلهام", "الهام", "أمل", "انسان", "إنسان", "نجاح", "تطوع", "خير", "عطاء", "inspir", "hope"]),
            (.calm, ["هادئ", "هدوء", "استرخاء", "طبيعة", "تأمل", "بحر", "calm", "relax", "chill"]),
        ]
        for (m, words) in table where words.contains(where: { t.contains($0) }) { return m }
        return nil
    }

    /// الطاقة من الوصف إن وُجدت كلمة واضحة
    static func energyHint(_ text: String) -> Double? {
        let t = text.lowercased()
        if ["هادئ", "ناعم", "خفيف", "بسيط", "calm", "soft"].contains(where: { t.contains($0) }) { return 0.25 }
        if ["قوي", "قوية", "حماس", "ضخم", "عالي", "powerful", "strong"].contains(where: { t.contains($0) }) { return 0.85 }
        return nil
    }
}

enum Instrument: Sendable { case piano, pluck, oud, marimba, bell }
enum DrumKit: Sendable { case none, soft, pop, epic, arabic, sport }
enum BassKind: Sendable { case sub, pop, arabic }
enum CompPattern: Sendable { case arp, offbeat, ostinato, strum }

/// إعدادات كل نوع: السرعة والمقام والآلات والإيقاع
struct MusicStyle: Sendable {
    var bpm: ClosedRange<Double>
    var scale: [Int]
    var progressions: [[Int]]
    var sevenths = false
    var chord: Instrument
    var lead: Instrument
    var pattern: CompPattern
    var pad = true
    var strings = false
    var drums: DrumKit
    var bass: BassKind
    var maxLevel = 4
    var melodySteps: [Int]? = nil      // درجات مسموحة للحن (خماسي)
    var roots: [Int]
    var reverb: Float
    var slowMelody = true

    static let major = [0, 2, 4, 5, 7, 9, 11]
    static let minor = [0, 2, 3, 5, 7, 8, 10]
    static let hijaz = [0, 1, 4, 5, 7, 8, 10]

    static func of(_ m: MusicMood) -> MusicStyle {
        switch m {
        case .inspiring:
            return MusicStyle(bpm: 84...96, scale: major, progressions: [[0, 4, 5, 3], [5, 3, 0, 4], [0, 3, 5, 4], [3, 0, 4, 5]],
                              chord: .piano, lead: .piano, pattern: .arp, strings: true, drums: .soft, bass: .sub,
                              roots: [0, 2, 5, 7], reverb: 0.32)
        case .calm:
            return MusicStyle(bpm: 66...76, scale: major, progressions: [[0, 4, 5, 3], [0, 3, 0, 4], [5, 3, 0, 4], [0, 5, 3, 4]],
                              sevenths: true, chord: .piano, lead: .piano, pattern: .arp, drums: .none, bass: .sub,
                              maxLevel: 3, roots: [0, 2, 5, 7], reverb: 0.38)
        case .cinematic:
            return MusicStyle(bpm: 76...88, scale: minor, progressions: [[0, 5, 2, 6], [0, 5, 3, 4], [0, 3, 5, 4], [5, 3, 0, 6]],
                              chord: .pluck, lead: .piano, pattern: .ostinato, strings: true, drums: .epic, bass: .sub,
                              roots: [2, 4, 5, 7], reverb: 0.36)
        case .happy:
            return MusicStyle(bpm: 112...124, scale: major, progressions: [[0, 4, 5, 3], [0, 3, 4, 4], [3, 4, 0, 5], [0, 5, 3, 4]],
                              chord: .pluck, lead: .marimba, pattern: .offbeat, pad: false, drums: .pop, bass: .pop,
                              roots: [0, 2, 5, 7], reverb: 0.18, slowMelody: false)
        case .corporate:
            return MusicStyle(bpm: 104...116, scale: major, progressions: [[0, 4, 5, 3], [5, 3, 0, 4], [0, 5, 3, 4], [3, 4, 5, 0]],
                              chord: .pluck, lead: .bell, pattern: .ostinato, drums: .pop, bass: .pop,
                              roots: [0, 2, 5, 7], reverb: 0.24, slowMelody: false)
        case .gulf:
            return MusicStyle(bpm: 88...100, scale: hijaz, progressions: [[0, 6, 0, 3], [0, 3, 6, 0], [3, 6, 0, 0], [0, 6, 3, 0]],
                              chord: .oud, lead: .oud, pattern: .strum, strings: true, drums: .arabic, bass: .arabic,
                              roots: [2, 4, 5], reverb: 0.26, slowMelody: false)
        case .romantic:
            return MusicStyle(bpm: 70...80, scale: major, progressions: [[0, 5, 1, 4], [3, 4, 2, 5], [0, 3, 1, 4], [0, 4, 5, 3]],
                              sevenths: true, chord: .piano, lead: .piano, pattern: .arp, strings: true, drums: .soft, bass: .sub,
                              roots: [0, 2, 5, 7], reverb: 0.34)
        case .sad:
            return MusicStyle(bpm: 62...72, scale: minor, progressions: [[0, 5, 3, 4], [0, 3, 5, 6], [5, 2, 3, 4], [0, 5, 2, 4]],
                              chord: .piano, lead: .piano, pattern: .arp, strings: true, drums: .none, bass: .sub,
                              maxLevel: 3, roots: [2, 4, 5, 7], reverb: 0.4)
        case .kids:
            return MusicStyle(bpm: 116...128, scale: major, progressions: [[0, 3, 4, 0], [0, 5, 3, 4], [0, 4, 3, 4], [3, 4, 0, 0]],
                              chord: .marimba, lead: .bell, pattern: .offbeat, pad: false, drums: .pop, bass: .pop,
                              melodySteps: [0, 1, 2, 4, 5], roots: [0, 2, 5, 7], reverb: 0.2, slowMelody: false)
        case .sport:
            return MusicStyle(bpm: 122...130, scale: minor, progressions: [[0, 5, 2, 6], [0, 6, 5, 6], [0, 3, 5, 4], [5, 6, 0, 0]],
                              chord: .pluck, lead: .pluck, pattern: .ostinato, drums: .sport, bass: .pop,
                              roots: [2, 4, 5, 7], reverb: 0.16, slowMelody: false)
        }
    }
}
