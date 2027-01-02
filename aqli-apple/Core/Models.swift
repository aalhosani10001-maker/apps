import Foundation

/// معلومة أو تصحيح تعلمه العقل
struct Fact: Codable, Identifiable, Equatable {
    enum Kind: String, Codable { case fact, fix }
    var id = UUID()
    var kind: Kind = .fact
    var text: String
    /// سياق التصحيح: السؤال الذي أخطأ فيه
    var about = ""
    var at = Date()
    /// تعلمه وحده من الكلام، لا بأمر صريح
    var auto = false
}

struct Doc: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var text: String
    var at = Date()
}

struct Skill: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var about: String
    /// كلمات تستدعي المهارة وحدها
    var words: [String] = []
    var body: String
    var group: String?
    var on = true
    var builtin = false
}

struct Source: Codable, Equatable, Hashable { var title: String; var url: String }

struct Msg: Codable, Identifiable, Equatable {
    var id = UUID()
    var mine: Bool
    var text: String
    /// ما أضيف للسؤال قبل إرساله للعقل (ذاكرة، ملفات، نتائج بحث)
    var extra = ""
    var thought = ""
    var at = Date()
    var sources: [Source] = []
    var skill: String?
    var learned: UUID?
    var learnedText: String?
    var cut = false
    var speed: Double?
}

struct Chat: Codable, Identifiable, Equatable {
    var id = UUID()
    var title = ""
    var at = Date()
    var msgs: [Msg] = []
    var pins: [UUID] = []
    var skill: String?
}

struct Prefs: Codable, Equatable {
    var name = "عقلي"
    var tone = ""
    var autoLearn = true
    var model = ""
    var welcomed = false
    var warmth = 0.7
    init() {}
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "عقلي"
        tone = try c.decodeIfPresent(String.self, forKey: .tone) ?? ""
        autoLearn = try c.decodeIfPresent(Bool.self, forKey: .autoLearn) ?? true
        model = try c.decodeIfPresent(String.self, forKey: .model) ?? ""
        welcomed = try c.decodeIfPresent(Bool.self, forKey: .welcomed) ?? false
        warmth = try c.decodeIfPresent(Double.self, forKey: .warmth) ?? 0.7
    }
}

/// كل ما تعلمه العقل، في ملف واحد قابل للنقل
struct Mind: Codable, Equatable {
    var facts: [Fact] = []
    var docs: [Doc] = []
    var skills: [Skill] = []
    var prefs = Prefs()
}
