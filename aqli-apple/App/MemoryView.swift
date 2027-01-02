import SwiftUI

struct MemoryView: View {
    @EnvironmentObject private var app: AppModel
    @State private var part = 0
    @State private var q = ""
    @State private var edit: Fact?
    @State private var doc: Doc?
    @State private var pick = false

    var body: some View {
        Screen(title: "الذاكرة") {
            IconButton(icon: "plus", label: "أضف", on: true) { if part == 2 { pick = true } else if part == 3 { app.toast = "المواضيع تُكتب وحدها من محادثاتك" } else { edit = Fact(kind: part == 1 ? .fix : .fact, text: "") } }
        } content: {
            Picker("القسم", selection: $part) { Text("معلومات").tag(0); Text("تصحيحات").tag(1); Text("ملفات").tag(2); Text("مواضيع").tag(3) }.pickerStyle(.segmented)
            if app.mind.facts.count + app.mind.docs.count + app.mind.digests.count > 8 { Field(title: "", hint: "ابحث في الذاكرة", text: $q) }
            if part == 2 { docs } else if part == 3 { topics } else { facts }
        }
        .sheet(item: $edit) { FactSheet(f: $0).environmentObject(app).arabicScreen() }
        .sheet(item: $doc) { DocSheet(d: $0).environmentObject(app).arabicScreen() }
        .sheet(isPresented: $pick) { FilePicker { u in if let d = try? Data(contentsOf: u) { app.keep(u, d) { _ in } } }.ignoresSafeArea() }
    }
    private func hit(_ s: String) -> Bool { q.isEmpty || Arabic.fold(s).contains(Arabic.fold(q)) }

    @ViewBuilder private var facts: some View {
        let list = app.mind.facts.filter { $0.kind == (part == 1 ? .fix : .fact) && hit($0.text + $0.about) }.reversed()
        if list.isEmpty {
            part == 1 ? Empty(icon: "checkmark.seal", title: "لا تصحيحات", text: "إذا أخطأ في جواب اضغط «صحّح» تحته، أو قل له «غلط، الصحيح…». يحفظها ولا يكررها.")
                : Empty(icon: "tray", title: "لا معلومات", text: "قل له «تذكر أن…» أو اضغط زر الإضافة.")
        }
        ForEach(Array(list)) { f in
            Button { edit = f } label: {
                VStack(alignment: .leading, spacing: 5) {
                    Text(f.text).multilineTextAlignment(.leading)
                    if !f.about.isEmpty { Text("عند: \(f.about)").font(.footnote).foregroundStyle(Color.soft).lineLimit(1) }
                    if f.auto { Text("تعلمها من كلامك").font(.footnote).foregroundStyle(Color.good) }
                }.panel(14)
            }.buttonStyle(.plain)
        }
    }
    @ViewBuilder private var topics: some View {
        let list = app.mind.digests.filter { hit($0.title + $0.text + $0.keys.joined()) }.sorted { $0.at > $1.at }
        if list.isEmpty { Empty(icon: "bubble.left.and.text.bubble.right", title: "لا مواضيع بعد", text: "إذا تركت محادثة كتب خلاصتها هنا. قل له «كلمتك عن كذا» فيرجع لها، حتى لو حذفت المحادثة.") }
        ForEach(list) { d in
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) { Text(d.title).font(.headline); Spacer(); Text(d.at, format: .dateTime.day().month()).font(.footnote).foregroundStyle(Color.soft) }
                Text(d.text).font(.subheadline).foregroundStyle(Color.soft).lineLimit(5)
                HStack(spacing: 18) {
                    if let c = d.chat, app.chats.contains(where: { $0.id == c }) { Button { app.openChat(c.uuidString); app.tab = 0 } label: { Text("افتح المحادثة").font(.footnote.bold()).foregroundStyle(Color.accent).frame(minHeight: 36) }.buttonStyle(.plain) }
                    else { Text(d.kind == .web ? "بحث من الإنترنت" : "المحادثة محذوفة").font(.footnote).foregroundStyle(Color.soft) }
                    Spacer()
                    Button { app.mind.digests.removeAll { $0.id == d.id } } label: { Text("انسها").font(.footnote.bold()).foregroundStyle(Color.soft).frame(minWidth: 44, minHeight: 36) }.buttonStyle(.plain)
                }
            }.panel(14)
        }
    }
    @ViewBuilder private var docs: some View {
        let list = app.mind.docs.filter { hit($0.name) }
        if list.isEmpty { Empty(icon: "doc.text", title: "لا ملفات", text: "أضف تقارير وأدلة وكتباً. يقرأها ويجاوبك منها ويذكر اسم الملف.") }
        ForEach(list) { d in
            Button { doc = d } label: { HStack(spacing: 14) { Image(systemName: "doc.text").font(.title3).foregroundStyle(Color.accent); VStack(alignment: .leading, spacing: 3) { Text(d.name).font(.body.weight(.medium)).lineLimit(2); Text("\(max(1, d.text.split(separator: " ").count)) كلمة").font(.footnote).foregroundStyle(Color.soft) }; Spacer() }.panel(14) }.buttonStyle(.plain)
        }
        MainButton(title: "اكتب معرفة طويلة", icon: "square.and.pencil", quiet: true) { doc = Doc(name: "", text: "") }
    }
}

struct FactSheet: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss
    @State var f: Fact
    var body: some View {
        let old = app.mind.facts.contains { $0.id == f.id }
        Sheet(title: f.kind == .fix ? "تصحيح" : "معلومة") {
            Field(title: f.kind == .fix ? "الصحيح" : "المعلومة", hint: f.kind == .fix ? "مدة الستوري 15 ثانية" : "اجتماع الفريق كل أحد الساعة 9", text: $f.text, lines: 3...10)
            if f.kind == .fix { Field(title: "متى يطبقها (اختياري)", hint: "عند السؤال عن…", text: $f.about, lines: 1...3) }
            MainButton(title: "احفظ") {
                f.text = f.text.trimmingCharacters(in: .whitespacesAndNewlines); guard !f.text.isEmpty else { return }
                if let i = app.mind.facts.firstIndex(where: { $0.id == f.id }) { app.mind.facts[i] = f } else { app.mind.facts.append(f) }; dismiss()
            }
            if old { MainButton(title: "انسها", icon: "trash", quiet: true) { app.mind.facts.removeAll { $0.id == f.id }; dismiss() } }
        }.presentationDetents([.medium, .large])
    }
}

struct DocSheet: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss
    @State var d: Doc
    @State private var sure = false
    var body: some View {
        let old = app.mind.docs.contains { $0.id == d.id }
        Sheet(title: old ? d.name : "معرفة جديدة") {
            Field(title: "الاسم", hint: "دليل التغطيات", text: $d.name)
            if d.text.count < 40000 { Field(title: "النص", hint: "الصق أو اكتب ما تريد أن يعرفه", text: $d.text, lines: 8...18) }
            else { Text(d.text.prefix(1500) + "…").font(.subheadline).foregroundStyle(Color.soft).panel() }
            if old { MainButton(title: "اسأله عن هذا الملف", icon: "bubble.left.fill") { app.newChat(); app.chat.pins = [d.id]; app.tab = 0; dismiss() } }
            MainButton(title: "احفظ", quiet: old) {
                let t = d.text.trimmingCharacters(in: .whitespacesAndNewlines); guard !t.isEmpty else { return }
                if d.name.isEmpty { d.name = String(t.prefix(30)) }
                if let i = app.mind.docs.firstIndex(where: { $0.id == d.id }) { app.mind.docs[i] = d } else { app.mind.docs.insert(d, at: 0) }; dismiss()
            }
            if old { MainButton(title: "احذف الملف", icon: "trash", quiet: true) { sure = true } }
        }
        .alert("حذف الملف من الذاكرة؟", isPresented: $sure) { Button("احذف", role: .destructive) { app.mind.docs.removeAll { $0.id == d.id }; dismiss() }; Button("إلغاء", role: .cancel) {} }
    }
}
