import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var down: Downloads
    @State private var share: ShareItem?
    @State private var pick: Pick?
    @State private var link = ""
    @State private var askLink = false
    @State private var wipe = false
    enum Pick: String, Identifiable { case backup, brain; var id: String { rawValue } }

    private var main: some View {
        #if DEBUG
        if AppModel.args.contains("-friends") { return AnyView(ScrollView { SeekCard().padding(18); FriendsCard().padding(18) }.background(Color.page)) }
        if AppModel.args.contains("-end") { return AnyView(ScrollView { BackupCard(share: $share) {}.padding(18) }.background(Color.page)) }
        #endif
        return AnyView(Screen(title: "العقل") { EmptyView() } content: {
            if case .failed(let w) = app.brain { Text("لم يعمل العقل: \(w). جرب إعادة فتح التطبيق، أو اختر «العقل السريع».").panel() }
            ForEach(Downloads.list) { BrainRow(file: $0.file, about: $0.about, size: $0.size) }
            ForEach(others, id: \.self) { BrainRow(file: $0, about: "أضفته أنت", size: nil) }
            HStack(spacing: 10) {
                MainButton(title: "عقل من رابط", icon: "link", quiet: true) { askLink = true }
                MainButton(title: "من ملف", icon: "folder", quiet: true) { pick = .brain }
            }

            head("أسلوبه")
            Field(title: "اسمه", hint: "عقلي", text: $app.mind.prefs.name)
            Field(title: "كيف يتكلم معك", hint: "مثال: مختصر، بلهجة إماراتية، وبدون مقدمات", text: $app.mind.prefs.tone, lines: 2...6)
            VStack(alignment: .leading, spacing: 8) {
                HStack { Text("أجوبته"); Spacer(); Text(app.mind.prefs.warmth < 0.45 ? "دقيقة وثابتة" : app.mind.prefs.warmth < 0.85 ? "متوازنة" : "خيالية ومتنوعة").foregroundStyle(Color.soft) }
                Slider(value: $app.mind.prefs.warmth, in: 0.1...1.2).tint(Color.solid).accessibilityLabel("أجوبته")
            }.panel()
            Toggle(isOn: $app.mind.prefs.autoLearn) { VStack(alignment: .leading, spacing: 3) { Text("يتعلم من كلامك وحده"); Text("يحفظ ما تذكره عن نفسك وعملك، ويخبرك كل مرة.").font(.footnote).foregroundStyle(Color.soft) } }.tint(Color.solid).panel()

            Toggle(isOn: $app.mind.prefs.autoWeb) { VStack(alignment: .leading, spacing: 3) { Text("يتحرى من الإنترنت وحده"); Text("إذا كان السؤال عن معلومة عامة أو لم يكن ملماً به. تخرج عبارة البحث فقط، لا كلامك ولا ملفاتك.").font(.footnote).foregroundStyle(Color.soft) } }.tint(Color.solid).panel()

            head("محرك البحث")
            SeekCard()

            head("الذكاءات الأخرى")
            Text("في البحث: يسأل أول 4 منها مع المواقع ويقارن، ويصلها السؤال وحده. وفي «اسأل الأقوى»: يجيبك أقواها مباشرة، ويصله كلام المحادثة المفتوحة. لا نرسل ذاكرتك ولا ملفاتك، إلا ما ظهر منها في كلام المحادثة نفسها. كل شركة تحفظ الأسئلة حسب نظام بلدها، وبعضها يستخدمها للتدريب، فلا ترسل أمراً سرياً.").font(.subheadline).foregroundStyle(Color.soft)
            FriendsCard()

            head("حفظ المخ")
            BackupCard(share: $share) { pick = .backup }

            head("إذا واجهت مشكلة")
            MainButton(title: "انسخ سجل التشخيص", icon: "stethoscope", quiet: true) { UIPasteboard.general.string = app.report; app.toast = "نُسخ. أرسله لكلود" }
            MainButton(title: "امسح كل ما تعلمه", icon: "trash", quiet: true) { wipe = true }
            Text("النسخة \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")").font(.footnote).foregroundStyle(Color.soft).frame(maxWidth: .infinity)
        })
    }
    var body: some View {
        main
        .sheet(item: $share) { ShareSheet(value: $0.value, done: { app.wentOut() }).presentationDetents([.medium, .large]) }
        .sheet(item: $pick) { p in FilePicker(types: [.item]) { u in
            if p == .backup { app.open(u) } else if u.pathExtension.lowercased() == "gguf" { down.adopt(u) } else { app.toast = "هذا ليس ملف عقل" }
        }.ignoresSafeArea() }
        .alert("رابط العقل", isPresented: $askLink) {
            TextField("رابط مباشر ينتهي بنوع الملف", text: $link).keyboardType(.URL).textInputAutocapitalization(.never)
            Button("نزّل") { if !down.custom(link) { app.toast = "الرابط لازم يكون مباشراً لملف عقل" }; link = "" }; Button("إلغاء", role: .cancel) {}
        } message: { Text("لتجربة عقل أحدث عند صدوره، بلا انتظار نسخة جديدة من التطبيق.") }
        .alert("مسح كل ما تعلمه؟", isPresented: $wipe) {
            Button("امسح", role: .destructive) { app.mind.facts = []; app.mind.docs = []; app.mind.digests = []; app.mind.todos = []; app.chats.forEach(app.delete); app.newChat(); Vault.clear(); app.toast = "مُسحت الذاكرة والمحادثات" }; Button("إلغاء", role: .cancel) {}
        } message: { Text("المعلومات والتصحيحات والملفات والمتابعات والخلاصات والمحادثات. لا يمكن التراجع. المهارات والعقل المثبت يبقيان.") }
    }
    private var others: [String] { Array(Set(down.files + Array(down.going.keys)).filter { f in !Downloads.list.contains { $0.file == f } }).sorted() }
    private func head(_ t: String) -> some View { Text(t).font(.title3.bold()).padding(.top, 14).accessibilityAddTraits(.isHeader) }
}

/// ثلاث طبقات: داخل الجهاز دائماً، نسخة خارجية، ونسخة يومية وحدها
struct BackupCard: View {
    @EnvironmentObject private var app: AppModel
    @Binding var share: ShareItem?
    let restore: () -> Void
    @State private var how = false
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            line("checkmark.shield.fill", Color.good, "إذا انمسح التطبيق", app.vaultAt.map { "محفوظ وحده في خزنة الآيفون، \(ago($0)). ثبّت التطبيق من جديد بنفس حساب التوقيع ويرجع كل شيء." } ?? "يُحفظ وحده في خزنة الآيفون بعد أول استخدام.")
            Divider().overlay(Color.line)
            line(app.due || app.outAt == nil ? "exclamationmark.triangle.fill" : "checkmark.shield.fill", app.due || app.outAt == nil ? Color.accent : Color.good, "إذا غيّرت الجوال أو ضاع", app.outAt.map { "آخر نسخة خارجية \(ago($0))." } ?? "لا توجد نسخة خارجية بعد. احفظ واحدة في الملفات على السحابة، وافتحها في الجوال الجديد.")
            HStack(spacing: 10) {
                MainButton(title: "احفظ نسخة", icon: "square.and.arrow.up") { if let u = app.backup() { share = ShareItem(value: u) } else { app.toast = "تعذر تجهيز النسخة" } }
                MainButton(title: "استرجع", icon: "square.and.arrow.down", quiet: true, action: restore)
            }
            Button { how = true } label: { Text("خلّه يحفظ نسخة كل يوم وحده").font(.subheadline.bold()).foregroundStyle(Color.accent).frame(maxWidth: .infinity, minHeight: 40) }.buttonStyle(.plain)
            Text("في النسخة المعلومات والتصحيحات والملفات والمهارات والمحادثات، بلا قفل. لا ترسلها لأحد. العقل نفسه ينزل من جديد.").font(.footnote).foregroundStyle(Color.soft)
        }
        .panel()
        .sheet(isPresented: $how) {
            Sheet(title: "نسخة كل يوم") {
                Text("تضبطها مرة واحدة من تطبيق الاختصارات الموجود في الآيفون:").foregroundStyle(Color.soft)
                ForEach(Array(["افتح تطبيق الاختصارات، ثم تبويب الأتمتة، واضغط زر الإضافة.", "اختر «وقت من اليوم»، وحدد وقتاً مثل 9 مساءً، يومياً، واختر التشغيل الفوري بلا سؤال.", "أضف إجراءً، وابحث عن «نسخة من مخ عقلي».", "أضف بعده إجراء «حفظ ملف»، واختر مجلداً في السحابة، وأوقف «اسأل أين تحفظ».", "احفظ، ثم شغّلها مرة بيدك لتتأكد أن الملف ظهر."].enumerated()), id: \.offset) { i, t in
                    HStack(alignment: .firstTextBaseline, spacing: 12) { Text("\(i + 1)").font(.headline).foregroundStyle(Color.accent); Text(t) }.panel(14)
                }
            }.arabicScreen()
        }
    }
    private func ago(_ d: Date) -> String {
        let n = Int(Date().timeIntervalSince(d) / 86400)
        return Date().timeIntervalSince(d) < 120 ? "الآن" : n == 0 ? "اليوم" : n == 1 ? "أمس" : n == 2 ? "قبل يومين" : n < 11 ? "قبل \(n) أيام" : "قبل \(n) يوماً"
    }
    private func line(_ i: String, _ c: Color, _ t: String, _ s: String) -> some View {
        HStack(alignment: .top, spacing: 12) { Image(systemName: i).foregroundStyle(c).font(.title3); VStack(alignment: .leading, spacing: 3) { Text(t).font(.headline); Text(s).font(.subheadline).foregroundStyle(Color.soft) } }.accessibilityElement(children: .combine)
    }
}

struct BrainRow: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var down: Downloads
    let file: String, about: String, size: Double?
    @State private var sure = false
    var body: some View {
        let have = down.files.contains(file), on = have && app.mind.prefs.model == file, g = down.going[file]
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(Downloads.title(file)).font(.headline).lineLimit(1)
                if on { Text(app.brain == .ready ? "يعمل الآن" : app.brain == .loading ? "يستعد" : "لم يعمل").font(.footnote.bold()).foregroundStyle(app.brain == .ready ? Color.good : .soft) }
                Spacer()
                if let size { Text("\(String(format: "%.1f", size)) قيقا").font(.subheadline).foregroundStyle(Color.soft) }
            }
            Text(about).font(.subheadline).foregroundStyle(Color.soft)
            if let g, !have {
                ProgressView(value: g.all > 0 ? min(1, Double(g.got) / Double(g.all)) : 0).tint(Color.solid)
                Text(g.error ?? (g.paused ? "متوقف" : g.all > 0 ? "\(Int(Double(g.got) / Double(g.all) * 100))% — \(String(format: "%.2f", Double(g.got) / 1e9)) من \(String(format: "%.2f", Double(g.all) / 1e9)) قيقا" : "يبدأ التنزيل…")).font(.footnote).monospacedDigit().foregroundStyle(Color.soft)
                HStack(spacing: 10) {
                    if g.paused || g.error != nil { btn("أكمل", main: true) { down.start(file) } } else { btn("أوقف مؤقتاً") { down.pause(file) } }
                    btn("إلغاء") { down.cancel(file) }
                }
            } else if have {
                if !on { HStack(spacing: 10) { btn("استخدمه", main: true) { app.use(file) }; btn("احذفه") { sure = true } } } else { btn("احذفه من الجهاز") { sure = true } }
            } else { btn("نزّله", main: file == Downloads.list[0].file) { down.start(file) } }
        }
        .panel()
        .alert("حذف «\(Downloads.title(file))»؟", isPresented: $sure) { Button("احذف", role: .destructive) { app.removeBrain(file) }; Button("إلغاء", role: .cancel) {} } message: { Text("تبقى الذاكرة والمهارات، وتقدر تنزله مرة ثانية.") }
    }
    private func btn(_ t: String, main: Bool = false, _ a: @escaping () -> Void) -> some View {
        Button(action: a) { Text(t).font(.subheadline.bold()).foregroundStyle(main ? .white : Color.ink).frame(maxWidth: .infinity, minHeight: 42).background(main ? Color.solid : Color.line, in: .rect(cornerRadius: 12)) }.buttonStyle(.plain)
    }
}

/// تنبيه في الشاشة الرئيسية قبل تثبيت العقل
struct BrainNotice: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var down: Downloads
    var body: some View {
        if let f = down.going.keys.sorted().first { BrainRow(file: f, about: "تقدر تقفل الشاشة، والتنزيل يكمل.", size: nil) }
        else {
            VStack(alignment: .leading, spacing: 12) {
                if case .failed(let w) = app.brain { Text("لم يعمل العقل: \(w)") } else { Text("ينقصه العقل. نزّله مرة واحدة، وبعدها يعمل بلا إنترنت.") }
                MainButton(title: "اختر العقل") { app.tab = 4 }
            }.panel()
        }
    }
}

struct WelcomeView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var down: Downloads
    @State private var pick = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Image("Mark").resizable().scaledToFit().frame(width: 84, height: 84).clipShape(.rect(cornerRadius: 20)).accessibilityHidden(true).padding(.top, 44)
                Text("عقلك الخاص، داخل جهازك").font(.system(size: 32, weight: .bold))
                line("lock", "خاص", "ذاكرتك وملفاتك لا تخرج من الآيفون. يخرج سؤالك فقط عند البحث.")
                line("brain", "يتعلم منك", "قل له «تذكر أن…» أو صحح له، فيلتزم.")
                line("wand.and.stars", "يتطور", "أضف له مهارات وملفات وعقولاً أحدث.")
                line("globe", "يتحرى", "يتحرى من مصادر موثوقة بدل أن يقول لا أعرف.")
                if app.back {
                    HStack(alignment: .top, spacing: 12) { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.good); Text("رجعت ذاكرتك السابقة: \(app.mind.facts.count) معلومة، \(app.mind.docs.count) ملف، \(app.chats.count) محادثة.") }.panel(14)
                } else {
                    Button { pick = true } label: { Text("عندي نسخة من مخ سابق").font(.headline).foregroundStyle(Color.accent).frame(maxWidth: .infinity, minHeight: 44) }.buttonStyle(.plain)
                }
                if down.files.isEmpty {
                    Text("ينزل العقل مرة واحدة: 4.2 قيقا. الأفضل على واي فاي.").font(.subheadline).foregroundStyle(Color.soft)
                    MainButton(title: "نزّل العقل وابدأ") { down.start(Downloads.list[0].file); app.mind.prefs.welcomed = true }
                    MainButton(title: "أختار لاحقاً", quiet: true) { app.mind.prefs.welcomed = true }
                } else { MainButton(title: "ابدأ") { app.mind.prefs.welcomed = true } }
            }
            .padding(24).frame(maxWidth: 560).frame(maxWidth: .infinity)
        }.foregroundStyle(Color.ink).background(Color.page.ignoresSafeArea())
        .sheet(isPresented: $pick) { FilePicker { app.open($0) }.ignoresSafeArea() }
    }
    private func line(_ i: String, _ t: String, _ s: String) -> some View {
        HStack(alignment: .top, spacing: 16) { Image(systemName: i).font(.title3).foregroundStyle(Color.accent).frame(width: 30); VStack(alignment: .leading, spacing: 2) { Text(t).font(.headline); Text(s).foregroundStyle(Color.soft) } }.accessibilityElement(children: .combine)
    }
}
