import SwiftUI

struct FriendsCard: View {
    @EnvironmentObject private var app: AppModel
    @State private var open: Friend?
    var body: some View {
        let on = app.friends.filter { !$0.key.isEmpty }, ready = app.friends.filter(\.open)
        VStack(alignment: .leading, spacing: 14) {
            box("جاهزة، بلا مفتاح ولا حساب", ready)
            Text("نماذج مفتوحة على خدمة سحابية أوروبية. لها حد في الدقيقة، فإذا ازدحمت ينتقل للتالي. الباقي اختياري لمن يريد أكثر.").font(.footnote).foregroundStyle(Color.soft)
            if !on.isEmpty { box("ربطتها أنت", on) }
            let free = app.friends.filter { $0.key.isEmpty && $0.free && !$0.open }
            if !free.isEmpty { box("مجانية بمفتاح من الشركة", free) }
            ForEach(Friend.groups, id: \.self) { g in
                let l = app.friends.filter { $0.key.isEmpty && !$0.free && ($0.group ?? "أضفتها أنت") == g }
                if !l.isEmpty { box(g == "أضفتها أنت" ? g : g + "، تحتاج رصيداً", l) }
            }
            Button { open = Friend(id: "x." + UUID().uuidString, name: "", base: "https://", page: "", free: false, about: "أضفته أنت", group: "أضفتها أنت") } label: { Text("أضف ذكاءً غير موجود هنا").font(.subheadline.bold()).foregroundStyle(Color.accent).frame(maxWidth: .infinity, minHeight: 50).background(Color.card, in: .rect(cornerRadius: 18)) }.buttonStyle(.plain)
        }
        .onAppear { if AppModel.args.contains("-link") { open = app.friends.first { !$0.open } } }
        .sheet(item: $open) { FriendSheet(f: $0).environmentObject(app).arabicScreen() }
    }
    private func box(_ t: String, _ l: [Friend]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(t).font(.headline)
            VStack(spacing: 0) { ForEach(Array(l.enumerated()), id: \.element.id) { i, f in if i > 0 { Divider().overlay(Color.line) }; row(f) } }
                .padding(.horizontal, 14).background(Color.card, in: .rect(cornerRadius: 18))
        }
    }
    private func row(_ f: Friend) -> some View {
        HStack(spacing: 12) {
            Button { if !f.open { open = f } } label: {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) { Text(f.name).font(.headline); if f.free, !f.open { Text("مجاني").font(.footnote.bold()).foregroundStyle(Color.good) } }
                    Text(f.open ? f.about : f.key.isEmpty ? f.about : f.on ? "مربوط" : "مربوط ومتوقف").font(.subheadline).foregroundStyle(Color.soft).multilineTextAlignment(.leading)
                }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }.buttonStyle(.plain)
            if !f.ready { Button { open = f } label: { Text("اربطه").font(.subheadline.bold()).foregroundStyle(Color.accent).frame(minWidth: 56, minHeight: 44) }.buttonStyle(.plain) }
            else { Toggle("تفعيل \(f.name)", isOn: Binding(get: { f.on }, set: { v in if let k = app.friends.firstIndex(where: { $0.id == f.id }) { app.friends[k].on = v } })).labelsHidden().tint(Color.solid) }
        }.padding(.vertical, 12)
    }
}

struct FriendSheet: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss
    @State var f: Friend
    @State private var models: [String] = []
    @State private var state = ""
    @State private var wait = false
    @State private var raw = ""
    private var mine: Bool { f.id.hasPrefix("x.") }
    var body: some View {
        Sheet(title: f.name.isEmpty ? "ذكاء جديد" : f.name) {
            how
            VStack(alignment: .leading, spacing: 6) {
                Text("المفتاح").font(.subheadline.weight(.semibold))
                SecureField("الصقه هنا", text: $f.key).textInputAutocapitalization(.never).autocorrectionDisabled().padding(13).background(Color.card, in: .rect(cornerRadius: 13)).overlay(RoundedRectangle(cornerRadius: 13).stroke(Color.line))
                Text("يُحفظ في خزنة هذا الآيفون فقط، ولا يدخل في نسخة المخ.").font(.footnote).foregroundStyle(Color.soft)
            }
            if !models.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("النموذج").font(.subheadline.weight(.semibold))
                    Picker("النموذج", selection: $f.model) { ForEach(models, id: \.self) { Text($0).tag($0) } }.pickerStyle(.wheel).frame(height: 120)
                }
            }
            if !state.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text(state).font(.subheadline)
                    if !raw.isEmpty { Button { UIPasteboard.general.string = f.name + "\n" + raw; app.toast = "نسخت التفاصيل" } label: { Label("انسخ تفاصيل الرفض", systemImage: "doc.on.doc").font(.footnote.bold()).foregroundStyle(Color.accent).frame(minHeight: 36) }.buttonStyle(.plain) }
                }.panel(14)
            }
            MainButton(title: wait ? "يجرب…" : models.isEmpty ? "جرّب واربط" : "احفظ النموذج", icon: "link") { link() }.disabled(wait || f.key.isEmpty)
            if app.friends.contains(where: { $0.id == f.id && !$0.key.isEmpty }) { MainButton(title: "افصله واحذف المفتاح", icon: "trash", quiet: true) { unlink() } }
        }
    }
    @ViewBuilder private var how: some View {
        if mine {
            Text("أي خدمة تدعم صيغة الاتصال الشائعة نفسها. خذ العنوان والمفتاح من صفحة المطورين فيها.").foregroundStyle(Color.soft)
            Field(title: "الاسم", hint: "اسم الخدمة", text: $f.name)
            Field(title: "عنوان الخدمة", hint: "https://", text: $f.base)
        } else if let u = URL(string: f.page) {
            VStack(alignment: .leading, spacing: 10) {
                Text("1. افتح صفحة المفاتيح وسجل دخولك.\n2. أنشئ مفتاحاً وانسخه.\n3. ارجع والصقه هنا.").lineSpacing(6)
                Link(destination: u) { Label("افتح صفحة المفاتيح", systemImage: "safari").font(.headline).foregroundStyle(Color.accent).frame(minHeight: 44) }
            }.panel()
        }
    }
    private func unlink() {
        if mine { app.friends.removeAll { $0.id == f.id } } else if let i = app.friends.firstIndex(where: { $0.id == f.id }) { app.friends[i].key = ""; app.friends[i].model = "" }
        dismiss()
    }
    private func link() {
        f.key = f.key.trimmingCharacters(in: .whitespacesAndNewlines); if f.name.isEmpty { f.name = "ذكاء آخر" }
        wait = true; state = "يتأكد من المفتاح…"; raw = ""
        Task {
            defer { wait = false }
            do {
                let r = try await Friends.link(f) { n in Task { @MainActor in if wait, n > 1 { state = "يجرب النموذج \(n)…" } } }
                f = r.friend; models = r.models
                if let i = app.friends.firstIndex(where: { $0.id == f.id }) { app.friends[i] = f } else { app.friends.append(f) }
                wait = false
                if let w = r.waiting { raw = w.raw; state = "رُبط ومفتاحك سليم، لكن: \(w.localizedDescription). سيعمل وحده عندما يفتح."; app.note("\(f.name): \(w.raw)") }
                else { state = "تم الربط، وجاوب على سؤال تجريبي. سيُستشار في البحث وفي «اسأل الأقوى»." }
                app.toast = "رُبط \(f.name)"
            } catch {
                wait = false; raw = (error as? Reject)?.raw ?? ""; state = "لم ينجح: \(error.localizedDescription)"
                app.note("\(f.name): \(error.localizedDescription) \(raw)")
            }
        }
    }
}
