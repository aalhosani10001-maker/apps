import SwiftUI

struct FriendsCard: View {
    @EnvironmentObject private var app: AppModel
    @State private var open: Friend?
    var body: some View {
        let on = app.friends.filter { !$0.key.isEmpty }, ready = app.friends.filter(\.open)
        VStack(alignment: .leading, spacing: 14) {
            box("جاهزة، بلا مفتاح ولا حساب", ready)
            Text("خدمات عامة بحد ضيق، وقد تزدحم أو تغيّر شروطها. المفتاح المجاني من جيميناي أو قروك أثبت وأقوى.").font(.footnote).foregroundStyle(Color.soft)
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
                DisclosureGroup("خيارات متقدمة") {
                    Text("اختار التطبيق النموذج المناسب. لا تغيّره إلا إذا كنت تعرف أنه متاح لحسابك.").font(.footnote).foregroundStyle(Color.soft)
                    Picker("النموذج", selection: $f.model) { ForEach(models, id: \.self) { Text($0).tag($0) } }.pickerStyle(.wheel).frame(height: 120)
                    MainButton(title: "جرّب هذا النموذج واحفظه", icon: "arrow.triangle.2.circlepath", quiet: true) { link() }.disabled(wait)
                }.tint(Color.accent)
            }
            if !state.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text(state).font(.subheadline)
                    if !raw.isEmpty { Button { UIPasteboard.general.string = f.name + "\n" + raw; app.toast = "نسخت التفاصيل" } label: { Label("انسخ تفاصيل الرفض", systemImage: "doc.on.doc").font(.footnote.bold()).foregroundStyle(Color.accent).frame(minHeight: 36) }.buttonStyle(.plain) }
                }.panel(14)
            }
            if models.isEmpty || wait { MainButton(title: wait ? "يجرب…" : "جرّب واربط", icon: "link") { link() }.disabled(wait || f.key.isEmpty) }
            else { MainButton(title: "تم", icon: "checkmark") { dismiss() } }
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

/// محرك البحث: جاهز بلا مفتاح، ومفتاح اختياري لحد أكبر
struct SeekCard: View {
    @EnvironmentObject private var app: AppModel
    @State private var e = Seek.engine
    @State private var state = ""
    @State private var wait = false
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(Seek.engine.key.isEmpty && Seek.engine == Seek.Engine() ? "يعمل الآن بلا مفتاح، بحد محدود. إذا وصلت لحده فأنشئ مفتاحاً مجانياً والصقه." : "يعمل بإعدادك.").font(.subheadline).foregroundStyle(Color.soft)
            Link(destination: URL(string: "https://app.tavily.com/home")!) { Label("افتح صفحة المفتاح", systemImage: "safari").font(.subheadline.bold()).foregroundStyle(Color.accent).frame(minHeight: 44) }
            SecureField("المفتاح، اختياري", text: $e.key).textInputAutocapitalization(.never).autocorrectionDisabled().padding(13).background(Color.page, in: .rect(cornerRadius: 13))
            DisclosureGroup("محرك آخر") {
                Text("ضع عنوان خدمة بحث ترد ببيانات منظمة، مثل بريف أو خادمك الخاص.").font(.footnote).foregroundStyle(Color.soft).frame(maxWidth: .infinity, alignment: .leading)
                TextField("https://", text: $e.url).textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL).environment(\.layoutDirection, .leftToRight).padding(13).background(Color.page, in: .rect(cornerRadius: 13))
            }.font(.subheadline).tint(Color.accent)
            if !state.isEmpty { Text(state).font(.subheadline) }
            HStack {
                Button { test() } label: { Text(wait ? "يجرب…" : "جرّب واحفظ").font(.subheadline.bold()).foregroundStyle(Color.accent).frame(minHeight: 44) }.disabled(wait)
                Spacer()
                Button { e = Seek.Engine(); Seek.engine = e; Keys.save(e); Seek.forget(); state = "رجع للمحرك الجاهز، ومُسحت النتائج المحفوظة." } label: { Text("ارجع للجاهز").font(.subheadline).foregroundStyle(Color.soft).frame(minHeight: 44) }
            }.buttonStyle(.plain)
        }.panel()
    }
    private func test() {
        e.key = e.key.trimmingCharacters(in: .whitespacesAndNewlines); e.url = e.url.trimmingCharacters(in: .whitespacesAndNewlines); if e.url.isEmpty { e.url = Seek.Engine().url }
        wait = true; let x = e
        Task {
            defer { wait = false }
            do {
                let n = try await Seek.ask(x, "الشارقة", 5).count; guard n > 0 else { state = "رد المحرك بلا نتائج، فلم يُحفظ."; return }
                Seek.engine = x; Keys.save(x); state = "يعمل، وحُفظ."
            } catch { state = "لم ينجح، وبقي المحرك السابق: \(error.localizedDescription)"; app.note("البحث: \(error.localizedDescription)") }
        }
    }
}
