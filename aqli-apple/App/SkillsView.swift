import SwiftUI

struct SkillsView: View {
    @EnvironmentObject private var app: AppModel
    @State private var edit: Skill?
    @State private var add = false
    @State private var pick = false
    @State private var paste = false
    @State private var q = ""
    private static let order = ["مهاراتك", "الكتابة", "العربية", "الترجمة", "البحث", "الإدارة", "الإعلام", "التفكير", "التطوير", "الحياة"]
    private var groups: [(String, [Skill])] {
        let f = Arabic.fold(q), all = app.mind.skills.filter { f.isEmpty || Arabic.fold($0.name + " " + $0.about).contains(f) }
        let d = Dictionary(grouping: all) { $0.id.hasPrefix("base.") ? $0.group ?? "مهاراتك" : "مهاراتك" }
        return d.sorted { (Self.order.firstIndex(of: $0.key) ?? 99, $0.key) < (Self.order.firstIndex(of: $1.key) ?? 99, $1.key) }.map { ($0.key, $0.value) }
    }

    var body: some View {
        Screen(title: "المهارات") {
            IconButton(icon: "plus", label: "أضف مهارة", on: true) { add = true }
        } content: {
            Text("يختار المهارة المناسبة من كلامك وحده، أو ثبّتها أنت من زر الإضافة في المحادثة.").font(.subheadline).foregroundStyle(Color.soft)
            Field(title: "", hint: "ابحث في المهارات", text: $q)
            ForEach(groups, id: \.0) { g, list in
                Text(g).font(.title3.bold()).padding(.top, 10).accessibilityAddTraits(.isHeader)
                VStack(spacing: 0) {
                    ForEach(Array(list.enumerated()), id: \.element.id) { i, s in
                        if i > 0 { Divider().overlay(Color.line) }
                        HStack(spacing: 12) {
                            Button { edit = s } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(s.name).font(.headline)
                                    if !s.about.isEmpty { Text(s.about).font(.subheadline).foregroundStyle(Color.soft).lineLimit(2).multilineTextAlignment(.leading) }
                                }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                            Toggle("تفعيل \(s.name)", isOn: Binding(get: { s.on }, set: { v in if let i = app.mind.skills.firstIndex(where: { $0.id == s.id }) { app.mind.skills[i].on = v } })).labelsHidden().tint(Color.solid)
                        }.padding(.vertical, 12)
                    }
                }.padding(.horizontal, 14).background(Color.card, in: .rect(cornerRadius: 18))
            }
        }
        .sheet(item: $edit) { SkillSheet(s: $0).environmentObject(app).arabicScreen() }
        .sheet(isPresented: $pick) { FilePicker { u in if let d = try? Data(contentsOf: u) { app.teach(d, u.lastPathComponent) } }.ignoresSafeArea() }
        .sheet(isPresented: $paste) { PasteSheet().environmentObject(app).arabicScreen() }
        .confirmationDialog("أضف مهارة", isPresented: $add, titleVisibility: .visible) {
            Button("من ملف") { pick = true }; Button("الصق نص مهارة") { paste = true }
            Button("اكتب مهارة جديدة") { edit = Skill(id: "user." + UUID().uuidString, name: "", about: "", body: "") }; Button("إلغاء", role: .cancel) {}
        }
    }
}

struct PasteSheet: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var t = ""
    var body: some View {
        Sheet(title: "الصق المهارة") {
            Text("انسخ نص المهارة كاملاً والصقه هنا.").foregroundStyle(Color.soft)
            Field(title: "", hint: "نص المهارة", text: $t, lines: 8...16)
            MainButton(title: "علّمه إياها") { guard t.count > 10 else { return }; app.teach(Data(t.utf8), "مهارة جديدة.md"); dismiss() }
        }
    }
}

struct SkillSheet: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss
    @State var s: Skill
    @State private var words = ""
    @State private var sure = false
    var body: some View {
        let old = app.mind.skills.contains { $0.id == s.id }
        Sheet(title: old ? s.name : "مهارة جديدة") {
            if old { MainButton(title: "استخدمها الآن", icon: "bubble.left.fill") { app.newChat(); app.chat.skill = s.id; app.tab = 0; dismiss() } }
            Field(title: "الاسم", hint: "كاتب الدعوات", text: $s.name)
            Field(title: "متى تفيد", hint: "كتابة دعوات الفعاليات الرسمية", text: $s.about, lines: 1...4)
            Field(title: "كلمات تستدعيها، بينها فاصلة", hint: "دعوة، بطاقة دعوة", text: $words, lines: 1...4)
            Field(title: "التعليمات", hint: "اكتب الخطوات والقواعد التي يلتزم بها", text: $s.body, lines: 8...24)
            MainButton(title: "احفظ", quiet: old) {
                guard !s.name.isEmpty, s.body.count > 5 else { app.toast = "اكتب الاسم والتعليمات"; return }
                s.words = words.split(whereSeparator: { "،,".contains($0) }).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                if let i = app.mind.skills.firstIndex(where: { $0.id == s.id }) { if app.mind.skills[i] != s { s.builtin = false; app.mind.skills[i] = s } } else { app.mind.skills.insert(s, at: 0) }; dismiss()
            }
            if old { MainButton(title: "احذف المهارة", icon: "trash", quiet: true) { sure = true } }
        }
        .onAppear { words = s.words.joined(separator: "، ") }
        .alert("حذف المهارة؟", isPresented: $sure) { Button("احذف", role: .destructive) { app.drop(s); dismiss() }; Button("إلغاء", role: .cancel) {} }
    }
}
