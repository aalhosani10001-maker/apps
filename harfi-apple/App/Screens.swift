import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var model: Model
    @State private var diag = false

    var body: some View {
        Screen(title: "حرفي") { EmptyView() } content: {
            if Res.keyboardMissing {
                VStack(alignment: .leading, spacing: 8) {
                    Label("الكيبورد محذوف من هذه النسخة", systemImage: "exclamationmark.triangle.fill").font(.headline).foregroundStyle(.orange)
                    Text("برنامج التوقيع حذف جزء الكيبورد أثناء التثبيت، لذلك لن يظهر في إعدادات الآيفون. أعد التوقيع وأوقف خيار حذف الإضافات (PlugIns أو Extensions)، ثم ثبّته فوق هذه النسخة.").font(.subheadline).fixedSize(horizontal: false, vertical: true)
                }.frame(maxWidth: .infinity, alignment: .leading).padding(16).background(Color.card, in: .rect(cornerRadius: 20))
            }
            VStack(alignment: .leading, spacing: 10) {
                Text("جرّبه هنا").font(.headline)
                TryField(cfg: $model.cfg, focus: Args.has("-type"))
                    .frame(height: 118)
                    .background(Color.page, in: .rect(cornerRadius: 14))
                Text("هذا المربع يفتح كيبورد حرفي مباشرة قبل أن تفعّله").font(.footnote).foregroundStyle(.secondary)
            }
            .padding(16).background(Color.card, in: .rect(cornerRadius: 20))

            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(done ? "الكيبورد جاهز" : "تفعيله في الآيفون").font(.headline)
                    Spacer()
                    if done { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                }
                step(1, "افتح إعدادات حرفي من الزر، ثم لوحات المفاتيح", model.enabled)
                step(2, "شغّل «حرفي»", model.enabled)
                step(3, "شغّل «السماح بالوصول الكامل» ليعمل الاهتزاز والحافظة وتصل تعديلاتك", model.report?.fullAccess ?? false)
                step(4, "في أي محادثة: اضغط مطولاً على كرة اللغات واختر حرفي", model.report != nil)
                Button {
                    if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
                } label: {
                    Text("فتح الإعدادات").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 13)
                        .foregroundStyle(Color(uiColor: .systemBackground)).background(Color.primary, in: .rect(cornerRadius: 14))
                }
                Text("ما تكتبه يبقى على جهازك. الإنترنت للصور المتحركة فقط إذا فعّلتها، وتُرسل كلمة البحث وحدها.").font(.footnote).foregroundStyle(.secondary)
            }
            .padding(16).background(Color.card, in: .rect(cornerRadius: 20))

            LanguagesCard()

            Section2(title: "حركات مفيدة") {
                tip("hand.tap", "ضغطة طويلة على الحرف", "رمزك الخاص أولاً، ثم بقية الأشكال")
                tip("space", "ضغطة طويلة على المسافة", "حرّك المؤشر بإصبعك")
                tip("delete.left", "سحب الحذف لليسار", "يمسح كلمة كلمة")
                tip("arrow.uturn.backward", "الحذف بعد التصحيح", "يرجّع ما كتبته ويتعلّمه")
                tip("square.grid.2x2", "زر المربعات بجانب الكلمات", "الحافظة والردود والزخرفة وتحسين الكلام", last: true)
            }
            Text("الوجوه المتحركة من جوجل، برخصة المشاع الإبداعي (نسبة المصنف 4.0)، وأُضيفت لها خلفية ملونة.").font(.caption2).foregroundStyle(.tertiary).multilineTextAlignment(.center).frame(maxWidth: .infinity)
            Button("سجل التشخيص") { diag = true }.font(.footnote).foregroundStyle(.secondary).frame(maxWidth: .infinity)
        }
        .sheet(isPresented: $diag) { DiagView().arabicScreen() }
    }
    private var done: Bool { model.enabled && (model.report?.fullAccess ?? false) }

    private func step(_ n: Int, _ t: String, _ ok: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: ok ? "checkmark.circle.fill" : "\(n).circle").foregroundStyle(ok ? Color.green : .secondary).font(.title3)
            Text(t).fixedSize(horizontal: false, vertical: true)
        }
    }
    private func tip(_ i: String, _ t: String, _ d: String, last: Bool = false) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Image(systemName: i).font(.title3).frame(width: 30)
                VStack(alignment: .leading, spacing: 2) { Text(t); Text(d).font(.footnote).foregroundStyle(.secondary) }
                Spacer(minLength: 0)
            }.padding(14)
            if !last { Divider().padding(.leading, 58) }
        }
    }
}

struct LanguagesCard: View {
    @EnvironmentObject private var model: Model
    @State private var all = false
    var body: some View {
        Section2(title: "لغات الكيبورد") {
            ForEach(model.cfg.langs, id: \.self) { id in
                HStack(spacing: 12) {
                    Text(Layouts.get(id).short).font(.footnote.weight(.bold)).frame(width: 38, height: 30).background(Color.page, in: .rect(cornerRadius: 8))
                    Text(Layouts.get(id).name)
                    Spacer()
                    if model.cfg.langs.first != id {
                        Button { move(id) } label: { Image(systemName: "arrow.up").frame(width: 40, height: 40) }.accessibilityLabel("رفع الترتيب")
                    }
                    if model.cfg.langs.count > 1 {
                        Button { model.cfg.langs.removeAll { $0 == id } } label: { Image(systemName: "minus.circle").frame(width: 40, height: 40) }.accessibilityLabel("إزالة")
                    }
                }
                .foregroundStyle(.primary).padding(.leading, 14).padding(.trailing, 6).frame(minHeight: 52)
                Divider().padding(.leading, 64)
            }
            if all {
                ForEach(Layouts.all.filter { !model.cfg.langs.contains($0.id) }, id: \.id) { l in
                    Button { model.cfg.langs.append(l.id) } label: {
                        HStack(spacing: 12) {
                            Text(l.short).font(.footnote.weight(.bold)).frame(width: 38, height: 30).background(Color.page, in: .rect(cornerRadius: 8))
                            Text(l.name)
                            Spacer()
                            Image(systemName: "plus.circle").padding(.trailing, 10)
                        }.contentShape(.rect)
                    }.foregroundStyle(.primary).padding(.leading, 14).padding(.trailing, 6).frame(minHeight: 50)
                    Divider().padding(.leading, 64)
                }
            }
            Button { withAnimation { all.toggle() } } label: {
                Text(all ? "إخفاء اللغات" : "إضافة لغة").frame(maxWidth: .infinity).frame(height: 50).contentShape(.rect)
            }.foregroundStyle(.primary).fontWeight(.semibold)
        }
    }
    private func move(_ id: String) {
        guard let i = model.cfg.langs.firstIndex(of: id), i > 0 else { return }
        withAnimation { model.cfg.langs.swapAt(i, i - 1) }
    }
}

struct FeaturesView: View {
    @EnvironmentObject private var model: Model
    @State private var forget = false
    var body: some View {
        Screen(title: "الخواص") { LiveKeyboard(cfg: model.cfg).padding(.horizontal, 10) } content: {
            ForEach(Config.groups) { g in
                Section2(title: g.title) {
                    ForEach(g.items) { i in
                        Toggle(isOn: Binding(get: { model.cfg[keyPath: i.key] }, set: { model.cfg[keyPath: i.key] = $0 })) {
                            HStack(spacing: 13) {
                                Image(systemName: i.icon).font(.system(size: 17)).frame(width: 38, height: 38).background(Color.page, in: .rect(cornerRadius: 10))
                                VStack(alignment: .leading, spacing: 2) { Text(i.title); Text(i.detail).font(.footnote).foregroundStyle(.secondary) }
                            }
                        }
                        .tint(.green).padding(.horizontal, 14).padding(.vertical, 10)
                        if i.id != g.items.last?.id { Divider().padding(.leading, 65) }
                    }
                    if g.title == "الكتابة الذكية", model.cfg.autocorrect {
                        Divider().padding(.leading, 65)
                        VStack(alignment: .leading, spacing: 10) {
                            Text("قوة التصحيح")
                            Picker("", selection: $model.cfg.strength) { Text("خفيف").tag(1); Text("متوسط").tag(2); Text("قوي").tag(3) }.pickerStyle(.segmented)
                        }.padding(14)
                    }
                    if g.title == "الكتابة الذكية" {
                        Divider().padding(.leading, 65)
                        Button("نسيان الكلمات التي تعلمها", role: .destructive) { forget = true }.frame(maxWidth: .infinity).frame(height: 50)
                    }
                }
            }
        }
        .confirmationDialog("يمسح كل ما تعلمه الكيبورد من كتابتك", isPresented: $forget, titleVisibility: .visible) {
            Button("مسح", role: .destructive) { Engine.forgetAll() }
        }
    }
}

struct SymbolsView: View {
    @EnvironmentObject private var model: Model
    @State private var lang = Args.value("-lang") ?? ""
    @State private var key = Args.value("-key") ?? ""
    @State private var text = ""
    private var id: String { model.cfg.langs.contains(lang) ? lang : model.cfg.langs[0] }
    private let quick = ["❤️", "😂", "🌹", "👍", "🙏", "🤲", "🔥", "⭐️", "✅", "🎉", "☕️", "📍", "📞", "©", "™", "°", "•", "→", "✓", "€", "﷼", "ﷺ", "﷽", "@"]

    var body: some View {
        Screen(title: "الرموز") {
            LiveKeyboard(cfg: model.cfg, lang: id, picked: key, onPick: { k in key = k; text = "" }).padding(.horizontal, 10)
        } content: {
            if model.cfg.langs.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(model.cfg.langs, id: \.self) { l in
                            Button { lang = l; key = "" } label: {
                                Text(Layouts.get(l).name).font(.subheadline.weight(.medium)).padding(.horizontal, 16).frame(height: 38)
                                    .foregroundStyle(l == id ? Color(uiColor: .systemBackground) : .primary)
                                    .background(l == id ? Color.primary : Color.card, in: .capsule)
                            }
                        }
                    }
                }
            }
            if key.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "hand.tap").font(.largeTitle).foregroundStyle(.secondary)
                    Text("اضغط أي حرف في الكيبورد فوق").font(.headline)
                    Text("ثم اختر الرمز الذي يظهر تحته. في الكتابة يطلع بالضغطة الطويلة.").font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }.frame(maxWidth: .infinity).padding(22).background(Color.card, in: .rect(cornerRadius: 20))
            } else { editor }
            if !mine.isEmpty {
                Section2(title: "رموزك في \(Layouts.get(id).name)") {
                    ForEach(mine, id: \.self) { k in
                        HStack {
                            Text(k).font(.title3).frame(width: 40)
                            Image(systemName: "arrow.left").foregroundStyle(.secondary)
                            Text(model.cfg.symbol(id, k)).font(.title3).lineLimit(1)
                            Spacer()
                            Button { set(k, "") } label: { Image(systemName: "trash").frame(width: 44, height: 44) }.foregroundStyle(.secondary).accessibilityLabel("حذف رمز \(k)")
                        }
                        .contentShape(.rect).onTapGesture { key = k; text = "" }
                        .padding(.leading, 12).padding(.trailing, 4).frame(minHeight: 50)
                        if k != mine.last { Divider().padding(.leading, 14) }
                    }
                }
            }
        }
    }
    private var mine: [String] { Set((model.cfg.symbols[id] ?? [:]).keys).union(Layouts.digits.filter { !model.cfg.symbol(id, $0).isEmpty }).sorted() }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("رمز الحرف «\(key)»").font(.headline)
                Spacer()
                let c = model.cfg.symbol(id, key)
                if !c.isEmpty {
                    Text(c).font(.title2).lineLimit(1)
                    Button("إزالة", role: .destructive) { set(key, "") }.font(.subheadline)
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 6) {
                ForEach(quick, id: \.self) { q in
                    Button { set(key, q) } label: {
                        Text(q).font(.title2).minimumScaleFactor(0.5).lineLimit(1).frame(maxWidth: .infinity).frame(height: 46)
                            .background(model.cfg.symbol(id, key) == q ? Color.primary.opacity(0.2) : Color.page, in: .rect(cornerRadius: 11))
                    }.foregroundStyle(.primary)
                }
            }
            HStack(spacing: 10) {
                TextField("أو اكتب أي رمز أو كلمة أو جملة", text: $text).padding(12).background(Color.page, in: .rect(cornerRadius: 12))
                    .onSubmit(add)
                Button("حفظ", action: add).fontWeight(.semibold).disabled(text.isEmpty)
            }
        }
        .padding(16).background(Color.card, in: .rect(cornerRadius: 20))
    }
    private func add() { if !text.isEmpty { set(key, text); text = "" } }
    private func set(_ k: String, _ v: String) { model.cfg.setSymbol(id, k, v) }
}

struct TextsView: View {
    @EnvironmentObject private var model: Model
    @State private var reply = ""
    @State private var mail = ""
    var body: some View {
        Screen(title: "النصوص") { EmptyView() } content: {
            Section2(title: "اختصارات") {
                Text("اكتب الاختصار ثم المسافة، فيتحول للنص الكامل").font(.footnote).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).padding(14)
                ForEach($model.cfg.shortcuts) { $s in
                    Divider().padding(.leading, 14)
                    HStack(spacing: 10) {
                        TextField("اختصار", text: $s.key).frame(width: 74).padding(10).background(Color.page, in: .rect(cornerRadius: 10)).autocorrectionDisabled()
                        TextField("النص الكامل", text: $s.text, axis: .vertical).lineLimit(1...4)
                        Button { let id = s.id; model.cfg.shortcuts.removeAll { $0.id == id } } label: { Image(systemName: "trash").frame(width: 40, height: 40) }.foregroundStyle(.secondary).accessibilityLabel("حذف")
                    }.padding(.leading, 12).padding(.trailing, 4).padding(.vertical, 6)
                }
                Divider().padding(.leading, 14)
                Button { model.cfg.shortcuts.append(Shortcut()) } label: { Label("إضافة اختصار", systemImage: "plus").frame(maxWidth: .infinity).frame(height: 50).contentShape(.rect) }.foregroundStyle(.primary).fontWeight(.semibold)
            }
            Section2(title: "إيميلاتي") {
                Text("تظهر فوق الحروف أول ما تبدأ بكتابتها. وأي إيميل تكتبه كاملاً يُحفظ هنا.").font(.footnote).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).padding(14)
                ForEach(model.cfg.emails, id: \.self) { m in
                    Divider().padding(.leading, 14)
                    HStack {
                        Text(m).lineLimit(1).truncationMode(.middle).frame(maxWidth: .infinity, alignment: .leading)
                        Button { model.cfg.emails.removeAll { $0 == m } } label: { Image(systemName: "trash").frame(width: 40, height: 40) }.foregroundStyle(.secondary).accessibilityLabel("حذف")
                    }.padding(.leading, 14).padding(.trailing, 4).padding(.vertical, 6)
                }
                Divider().padding(.leading, 14)
                HStack(spacing: 10) {
                    TextField("أضف إيميلاً", text: $mail).keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("إضافة") {
                        let t = mail.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                        if !model.cfg.emails.contains(t) { model.cfg.emails.append(t) }
                        mail = ""
                    }.fontWeight(.semibold).disabled(!TextOps.isMail(mail.trimmingCharacters(in: .whitespacesAndNewlines)))
                }.padding(14)
            }
            Section2(title: "ردود جاهزة") {
                ForEach(model.cfg.replies, id: \.self) { r in
                    HStack {
                        Text(r).frame(maxWidth: .infinity, alignment: .leading)
                        Button { model.cfg.replies.removeAll { $0 == r } } label: { Image(systemName: "trash").frame(width: 40, height: 40) }.foregroundStyle(.secondary).accessibilityLabel("حذف")
                    }.padding(.leading, 14).padding(.trailing, 4).padding(.vertical, 6)
                    Divider().padding(.leading, 14)
                }
                HStack(spacing: 10) {
                    TextField("اكتب رداً جديداً", text: $reply, axis: .vertical).lineLimit(1...4)
                    Button("إضافة") {
                        let t = reply.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !t.isEmpty, !model.cfg.replies.contains(t) { model.cfg.replies.append(t) }
                        reply = ""
                    }.fontWeight(.semibold).disabled(reply.isEmpty)
                }.padding(14)
            }
        }
    }
}

struct LookView: View {
    @EnvironmentObject private var model: Model
    var body: some View {
        Screen(title: "المظهر") { LiveKeyboard(cfg: model.cfg).padding(.horizontal, 10) } content: {
            HStack(spacing: 10) {
                ForEach(Theme.all, id: \.id) { t in
                    Button { model.cfg.theme = t.id; model.cfg.followSystem = false } label: {
                        VStack(spacing: 8) {
                            RoundedRectangle(cornerRadius: 14).fill(Color(uiColor: t.bg)).frame(height: 62)
                                .overlay { HStack(spacing: 4) { ForEach(["ح", "ر", "ف"], id: \.self) { l in
                                    Text(l).foregroundStyle(Color(uiColor: t.text)).frame(width: 24, height: 32).background(Color(uiColor: t.key), in: .rect(cornerRadius: 7))
                                } } }
                                .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(on(t) ? Color.primary : .gray.opacity(0.25), lineWidth: on(t) ? 2.5 : 1) }
                            Text(t.name).font(.subheadline.weight(on(t) ? .bold : .regular))
                        }
                    }.foregroundStyle(.primary)
                }
            }
            Section2(title: "الألوان") {
                Toggle("يتبع وضع الجهاز الفاتح والداكن", isOn: $model.cfg.followSystem).tint(.green).padding(14)
                Divider().padding(.leading, 14)
                HStack {
                    Text("لون التمييز")
                    Spacer()
                    ForEach(Theme.accents, id: \.id) { a in
                        Button { model.cfg.accent = a.id } label: {
                            Circle().fill(a.color.map { Color(uiColor: $0) } ?? Color.gray).frame(width: 28, height: 28).padding(4)
                                .overlay { if model.cfg.accent == a.id { Circle().strokeBorder(Color.primary, lineWidth: 2) } }
                        }.accessibilityLabel(a.name)
                    }
                }.padding(.horizontal, 14).padding(.vertical, 10)
            }
            Section2(title: "الحجم والشكل") {
                slider("ارتفاع الكيبورد", $model.cfg.height, 0.85...1.2)
                slider("حجم الحروف", $model.cfg.letterSize, 0.8...1.25)
                slider("استدارة الزوايا", $model.cfg.corner, 0...1)
                slider("المسافة بين المفاتيح", $model.cfg.gap, 0...1)
                slider("مدة الضغطة الطويلة", $model.cfg.holdDelay, 0.2...0.6)
                Toggle("إظهار شكل المفاتيح", isOn: $model.cfg.keyShapes).tint(.green).padding(14)
                Divider().padding(.leading, 14)
                Toggle("حروف عريضة", isOn: $model.cfg.bold).tint(.green).padding(14)
                Divider().padding(.leading, 14)
                VStack(alignment: .leading, spacing: 10) {
                    Text("كتابة بيد واحدة")
                    Picker("", selection: $model.cfg.oneHand) { Text("بالعرض الكامل").tag("off"); Text("يمين").tag("right"); Text("يسار").tag("left") }.pickerStyle(.segmented)
                }.padding(14)
            }
            Button("إرجاع المظهر الأصلي") {
                let d = Config()
                withAnimation {
                    model.cfg.theme = d.theme; model.cfg.accent = d.accent; model.cfg.height = d.height; model.cfg.letterSize = d.letterSize
                    model.cfg.corner = d.corner; model.cfg.gap = d.gap; model.cfg.keyShapes = d.keyShapes; model.cfg.bold = d.bold
                    model.cfg.oneHand = d.oneHand; model.cfg.followSystem = d.followSystem; model.cfg.holdDelay = d.holdDelay
                }
            }.frame(maxWidth: .infinity).foregroundStyle(.secondary)
        }
    }
    private func on(_ t: Theme) -> Bool { !model.cfg.followSystem && model.cfg.theme == t.id }
    private func slider(_ t: String, _ v: Binding<Double>, _ r: ClosedRange<Double>) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) { Text(t).frame(width: 140, alignment: .leading); Slider(value: v, in: r).accessibilityLabel(t) }.padding(.horizontal, 14).padding(.vertical, 10)
            Divider().padding(.leading, 14)
        }
    }
}

struct DiagView: View {
    @EnvironmentObject private var model: Model
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false
    private var text: String {
        let r = model.report
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        return """
        حرفي \(v)
        نظام الآيفون \(UIDevice.current.systemVersion)
        مضاف في الإعدادات: \(model.enabled ? "نعم" : "لا")
        آخر ظهور للكيبورد: \(r.map { $0.date.formatted(.dateTime.locale(Locale(identifier: "ar@numbers=latn"))) } ?? "لم يظهر بعد")
        جزء الكيبورد: \(Res.keyboardMissing ? "محذوف" : "موجود")
        الوصول الكامل: \(r.map { $0.fullAccess ? "نعم" : "لا" } ?? "غير معروف")
        قنوات التطبيق: \(SharedBox.channels)
        قنوات الكيبورد: \(r?.note ?? "غير معروف")
        القاموس: \(Engine.shared.ready ? "محمّل" : "غير محمّل")، كلمات متعلمة: \(Engine.shared.learnedCount)
        ذكاء الجهاز: \(TextOps.smartAvailable ? "متاح" : "غير متاح")
        آخر عطل: \(UserDefaults.standard.string(forKey: "lastCrash") ?? "لا يوجد")
        """
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack { Text("سجل التشخيص").font(.title2.bold()); Spacer(); Button("تم") { dismiss() } }
            Text(text).font(.callout).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
            Button(copied ? "نُسخ" : "نسخ السجل") { UIPasteboard.general.string = text; copied = true }.fontWeight(.semibold)
            Spacer()
        }.padding(22)
    }
}

/// للاختبار: مربع نص عادي يفتح الكيبورد الحقيقي من النظام
struct RealKeyboardView: View {
    @State private var t = ""
    @FocusState private var f: Bool
    var body: some View {
        TextField("مربع عادي", text: $t, axis: .vertical).font(.title3).padding().focused($f).accessibilityIdentifier("real")
            .frame(maxHeight: .infinity, alignment: .top).onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { f = true } }
    }
}
