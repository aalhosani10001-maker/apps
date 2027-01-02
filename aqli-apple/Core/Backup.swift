import Foundation

/// نسخة كاملة من «المخ»: ما تعلمه والمهارات والملفات والمحادثات
struct Snapshot: Codable {
    var version = 2
    var at = Date()
    var mind: Mind
    var chats: [Chat]

    init(mind: Mind, chats: [Chat]) {
        self.mind = mind
        // ما أضيف للسؤال من ملفات ونتائج بحث يُبنى من جديد، فلا نضخم به النسخة
        self.chats = chats.map { c in var c = c; c.msgs = c.msgs.map { m in var m = m; m.extra = ""; m.thought = ""; return m }; return c }
    }
    /// يقرأ النسخ الجديدة ونسخ الإصدار الأول (الذاكرة وحدها)
    static func read(_ d: Data) -> Snapshot? {
        if let s = try? JSONDecoder().decode(Snapshot.self, from: d) { return s }
        return (try? JSONDecoder().decode(Mind.self, from: d)).map { Snapshot(mind: $0, chats: []) }
    }
    var data: Data? { try? JSONEncoder().encode(self) }
    /// للخزنة: نسقط الأقدم والأكبر إن زاد الحجم، والمعلومات والتصحيحات لا تسقط أبداً
    func fit(_ limit: Int) -> (Data, whole: Bool)? {
        var s = self, whole = true
        while let d = s.data {
            if d.count <= limit { return (d, whole) }
            whole = false
            if s.chats.count > 5 { s.chats = Array(s.chats.sorted { $0.at > $1.at }.prefix(s.chats.count / 2)) }
            else if !s.mind.docs.isEmpty { s.mind.docs.sort { $0.text.count < $1.text.count }; s.mind.docs.removeLast() }
            else if !s.chats.isEmpty { s.chats = [] }
            else { return (d, whole) }
        }
        return nil
    }
}

extension Mind {
    /// يدمج نسخة في الموجود بلا تكرار ولا حذف. يرجع عدد ما أضيف
    mutating func merge(_ m: Mind) -> Int {
        var n = 0
        for f in m.facts where !facts.contains(where: { $0.id == f.id || ($0.kind == f.kind && $0.text == f.text) }) { facts.append(f); n += 1 }
        for d in m.docs where !docs.contains(where: { $0.id == d.id || ($0.name == d.name && $0.text == d.text) }) { docs.append(d); n += 1 }
        for s in m.skills {
            guard let i = skills.firstIndex(where: { $0.id == s.id }) else { if !s.builtin { skills.append(s); n += 1 }; continue }
            if skills[i].builtin, !s.builtin { skills[i] = s; n += 1 } else { skills[i].on = s.on }
        }
        for g in m.digests where !digests.contains(where: { $0.id == g.id || ($0.title == g.title && $0.text == g.text) }) { digests.append(g); n += 1 }
        for t in m.todos where !todos.contains(where: { $0.id == t.id }) { todos.append(t); n += 1 }
        if prefs.tone.isEmpty { prefs.tone = m.prefs.tone }
        if prefs.name == "عقلي", !m.prefs.name.isEmpty { prefs.name = m.prefs.name }
        return n
    }
}
