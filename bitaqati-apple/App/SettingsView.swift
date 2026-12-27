import SwiftUI
import UserNotifications

struct SettingsView: View {
    @EnvironmentObject private var store: Store
    @State private var guide: GuideView.Kind?
    @State private var card: Card?
    @State private var cat: Cat?
    @State private var newCat = false
    @State private var share: ShareItem?
    @State private var importing = false
    @State private var note: String?
    @State private var askWipe = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    link("الدفع من المحفظة", store.prefs.lastPay) { guide = .pay }
                    link("الشراء من الإنترنت (رسائل البنك)", store.prefs.lastSms) { guide = .sms }
                    Button("جرّب التنبيه الآن") { Task { if await Notifier.permission() { await store.sendTest(); note = "اخرج للشاشة الرئيسية، يصلك التنبيه بعد 4 ثوانٍ. اضغط عليه مطوّلاً واختر." } else { note = "التنبيهات مغلقة. افتحها من إعدادات الآيفون، ثم بطاقاتي." } } }
                } header: { Text("الربط") }
                Section {
                    ForEach(store.cards) { c in
                        Button { card = c } label: { HStack { RoundedRectangle(cornerRadius: 3).fill(Palette.card(c.color)).frame(width: 28, height: 19); Text(c.name); Spacer(); Text(c.purpose).font(.footnote).foregroundStyle(Color.soft).lineLimit(1) } }.foregroundStyle(Color.ink)
                    }.onMove { store.moveCards($0, $1) }
                    Button("أضف بطاقة") { card = Card(name: "", color: store.cards.count % Palette.cards.count) }
                } header: { Text("البطاقات") } footer: { Text("البطاقات تُضاف وحدها مع أول دفعة. غيّر اسمها وهدفها ولونها من هنا.") }
                Section {
                    ForEach(store.cats) { c in
                        Button { cat = c } label: { HStack { Image(systemName: c.icon).foregroundStyle(Palette.cat(c.color)).frame(width: 30); Text(c.name) } }.foregroundStyle(Color.ink)
                    }.onMove { store.moveCats($0, $1) }
                    Button("أضف تصنيفاً") { newCat = true }
                } header: { Text("التصنيفات") } footer: { Text("اضغط مطوّلاً واسحب لتغيير الترتيب.") }
                Section {
                    Toggle("صنّف المتاجر المعروفة تلقائياً", isOn: $store.prefs.auto)
                    Toggle("ذكّرني 9 مساءً بغير المصنّف", isOn: $store.prefs.nightly)
                    Toggle("قفل ببصمة الوجه", isOn: $store.prefs.lock)
                    Stepper("يبدأ الشهر يوم \(store.prefs.startDay)", value: $store.prefs.startDay, in: 1...28)
                } header: { Text("التفضيلات") } footer: { Text("المتجر الذي صنّفته مرتين بنفس التصنيف يُصنّف وحده بعدها. واجعل بداية الشهر يوم راتبك إن أردت.") }
                Section {
                    Button("حفظ نسخة احتياطية") { share = store.backup().map { ShareItem(url: $0) } }
                    Button("استرجاع نسخة") { importing = true }
                    Button("نسخ شكل آخر رسالة بنك (بلا أرقام)") {
                        let m = UserDefaults.standard.string(forKey: "lastShape") ?? ""
                        UIPasteboard.general.string = m; note = m.isEmpty ? "لم تصل رسالة بعد" : "تم النسخ، وكل الأرقام فيها أصفار"
                    }
                    Button("نسخ سجل التشخيص") { UIPasteboard.general.string = store.report; note = "تم النسخ" }
                    Button("مسح كل البيانات", role: .destructive) { askWipe = true }
                } header: { Text("بياناتك") } footer: { Text(store.vaultNote.isEmpty ? "كل شيء محفوظ على جهازك فقط، ومعه نسخة تلقائية ترجع بعد حذف التطبيق وتثبيته." : store.vaultNote) }
            }
            .navigationTitle("الإعدادات")
        }
        .sheet(item: $guide) { GuideView(kind: $0).environmentObject(store).arabicScreen() }
        .sheet(item: $card) { EditCard(c: $0).environmentObject(store).arabicScreen() }
        .sheet(item: $cat) { EditCat(c: $0).environmentObject(store).arabicScreen() }
        .sheet(isPresented: $newCat) { EditCat(c: nil).environmentObject(store).arabicScreen() }
        .sheet(item: $share) { ShareSheet(url: $0.url) }
        .sheet(isPresented: $importing) { ImportSheet { note = store.restore($0) ? "رجعت بياناتك" : "هذا الملف ليس نسخة من بطاقاتي" } }
        .alert(note ?? "", isPresented: Binding(get: { note != nil }, set: { if !$0 { note = nil } })) { Button("تمام") {} }
        .alert("مسح كل البيانات؟", isPresented: $askWipe) { Button("امسح", role: .destructive) { store.wipe() }; Button("إلغاء", role: .cancel) {} } message: { Text("تُحذف كل العمليات والبطاقات والنسخة التلقائية نهائياً.") }
        .onChange(of: store.testDone) { _, n in if let n { note = "التنبيه يعمل، واخترت «\(n)». حُذفت عملية التجربة."; store.testDone = nil } }
    }
    private func link(_ n: String, _ last: Date?, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            HStack {
                Image(systemName: last == nil ? "circle.dashed" : "checkmark.circle.fill").foregroundStyle(last == nil ? Color.warn : .accent)
                VStack(alignment: .leading) { Text(n).foregroundStyle(Color.ink); Text(last.map { "آخر وصول: \(Fmt.day($0)) \(Fmt.date($0, "h:mm a"))" } ?? "لم يصل شيء بعد، اضغط للخطوات").font(.footnote).foregroundStyle(Color.soft) }
            }
        }
    }
}

struct WelcomeView: View {
    @EnvironmentObject private var store: Store
    @State private var guide = false
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            Spacer()
            Text("كل بطاقة،\nووين راح مالها").font(.system(size: 38, weight: .bold)).lineSpacing(4)
            row("creditcard.fill", "تدفع", "بأبل باي كالمعتاد، من أي بطاقة.")
            row("bell.badge.fill", "يسألك", "يصلك تنبيه فتختار: بقالة، دكان، دين، أو تصنيف من عندك.")
            row("chart.bar.xaxis", "تعرف", "آخر الشهر ترى كل بطاقة وأين ذهب مالها.")
            Spacer()
            MainButton(title: "ابدأ الربط") { Task { _ = await Notifier.permission(); guide = true } }
            Button("لاحقاً") { store.prefs.welcomed = true }.frame(maxWidth: .infinity, minHeight: 44)
        }
        .padding(26).frame(maxWidth: 560).frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(Color.ink).tint(.accent).background(Color.page.ignoresSafeArea())
        .sheet(isPresented: $guide, onDismiss: { store.prefs.welcomed = true }) { GuideView(kind: .pay).environmentObject(store).arabicScreen() }
    }
    private func row(_ i: String, _ t: String, _ d: String) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: i).font(.title2).foregroundStyle(Color.accent).frame(width: 36)
            VStack(alignment: .leading, spacing: 3) { Text(t).font(.headline); Text(d).foregroundStyle(Color.soft) }
        }
    }
}

/// خطوات الربط، مع الكلمات كما تظهر على نظام بالإنجليزية
struct GuideView: View {
    enum Kind: String, Identifiable { case pay, sms; var id: String { rawValue } }
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    let kind: Kind

    private var steps: [(String, [String])] {
        kind == .pay ? [
            ("اضغط الزر بالأسفل. يفتح تطبيق الاختصارات على أتمتة جديدة.", ["Automation", "+"]),
            ("اختر المحفظة. في الأنظمة الأقدم اسمها «معاملة».", ["Wallet", "Transaction"]),
            ("حدد كل بطاقاتك، ثم اختر التشغيل الفوري وأوقف الإشعار عند التشغيل.", ["Run Immediately", "Notify When Run"]),
            ("اضغط التالي، ثم اختر أتمتة فارغة أو اختصاراً جديداً.", ["Next", "New Blank Automation", "Create New Shortcut"]),
            ("ابحث عن «بطاقاتي» واختر «سجّل عملية الدفع»، ثم افتح السهم بجانبها.", ["Add Action", "\u{200E}>"]),
            ("في كل خانة اضغط مدخل الاختصار، ثم اضغط عليه مرة ثانية واختر ما يطابقها.", ["Shortcut Input", "Amount", "Merchant", "Card"]),
            ("احفظ، وادفع أول مرة. إن طلب الإذن فاختر السماح دائماً.", ["Done", "Always Allow"]),
        ] : [
            ("اضغط الزر بالأسفل. يفتح تطبيق الاختصارات على أتمتة جديدة.", ["Automation", "+"]),
            ("اختر الرسائل، وحدد مرسل رسائل البنك، أو كلمة تتكرر في رسائل الشراء.", ["Message", "Sender", "Message Contains"]),
            ("اختر التشغيل الفوري.", ["Run Immediately"]),
            ("ابحث عن «بطاقاتي» واختر «سجّل من رسالة البنك».", ["Next", "New Blank Automation"]),
            ("في خانة الرسالة اختر مدخل الاختصار، ثم احفظ.", ["Shortcut Input", "Done"]),
        ]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text(kind == .pay ? "مرة واحدة فقط، نحو دقيقتين. بعدها كل دفعة تصل وحدها." : "مشغّل المحفظة يخص الدفع بتقريب الآيفون. الشراء من الإنترنت والتطبيقات نلتقطه من رسالة البنك، ولا تتكرر العملية إن وصلت من الجهتين.").foregroundStyle(Color.soft)
                    ForEach(Array(steps.enumerated()), id: \.offset) { i, s in
                        HStack(alignment: .top, spacing: 14) {
                            Text("\(i + 1)").font(.headline).foregroundStyle(.white).frame(width: 32, height: 32).background(Color.solid, in: .circle)
                            VStack(alignment: .leading, spacing: 8) {
                                Text(s.0).fixedSize(horizontal: false, vertical: true)
                                VStack(alignment: .leading, spacing: 6) {
                                    ForEach(s.1, id: \.self) { w in
                                        Text(w).font(.footnote.weight(.semibold)).padding(.horizontal, 10).padding(.vertical, 5).background(Color.accent.opacity(0.12), in: .rect(cornerRadius: 7)).foregroundStyle(Color.accent)
                                    }
                                }
                            }
                        }
                    }
                    if kind == .pay { Text("إن لم تصل دفعة، تأكد أن بيانات الهاتف مفتوحة لتطبيق المحفظة من إعدادات الآيفون.").font(.footnote).foregroundStyle(Color.soft).panel(14) }
                    if let d = kind == .pay ? store.prefs.lastPay : store.prefs.lastSms { Label("الربط يعمل. آخر وصول: \(Fmt.day(d)) \(Fmt.date(d, "h:mm a"))", systemImage: "checkmark.circle.fill").foregroundStyle(Color.accent) }
                }.padding(20).frame(maxWidth: 560).frame(maxWidth: .infinity)
            }
            .safeAreaInset(edge: .bottom) {
                MainButton(title: "افتح الاختصارات") {
                    openURL(URL(string: "shortcuts://create-automation")!) { ok in if !ok { openURL(URL(string: "shortcuts://")!) } }
                }.padding(16).background(.bar)
            }
            .foregroundStyle(Color.ink).background(Color.page.ignoresSafeArea())
            .navigationTitle(kind == .pay ? "ربط أبل باي" : "ربط رسائل البنك").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("تم") { dismiss() } } }
        }
    }
}
