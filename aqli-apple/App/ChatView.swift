import SwiftUI
import PhotosUI

struct ChatView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var down: Downloads
    @State private var text = ""
    @State private var panel: Panel?
    @State private var photo: PhotosPickerItem?
    @State private var pickPhoto = false
    @State private var shown = 40
    @FocusState private var typing: Bool
    enum Panel: Identifiable { case list, plus, file, skill, fix(Msg), sources(Msg), thought(Msg), more(Msg), who(Msg), pages(Msg), share(ShareItem)
        var id: String { switch self { case .list: "l"; case .plus: "p"; case .file: "f"; case .skill: "s"; case .fix(let m): "x\(m.id)"; case .sources(let m): "o\(m.id)"; case .thought(let m): "t\(m.id)"; case .more(let m): "m\(m.id)"; case .who(let m): "w\(m.id)"; case .pages(let m): "g\(m.id)"; case .share(let s): "h\(s.id)" } } }

    var body: some View {
        VStack(spacing: 0) {
            top
            if app.chat.msgs.isEmpty { start } else { talk }
            composer
        }
        .foregroundStyle(Color.ink).background(Color.page.ignoresSafeArea())
        .sheet(item: $panel) { p in sheet(p).environmentObject(app).arabicScreen() }
        .photosPicker(isPresented: $pickPhoto, selection: $photo, matching: .images)
        .onChange(of: photo) { _, p in
            guard let p else { return }; photo = nil
            Task { if let d = try? await p.loadTransferable(type: Data.self) { attach(URL(fileURLWithPath: "/صورة \(Date().formatted(.dateTime.hour().minute().locale(Locale(identifier: "en_GB")))).jpg"), d) } }
        }
    }

    private var top: some View {
        HStack(spacing: 4) {
            IconButton(icon: "line.3.horizontal", label: "المحادثات السابقة") { typing = false; panel = .list }
            Spacer(minLength: 4)
            VStack(spacing: 1) {
                Text(app.mind.prefs.name.isEmpty ? "عقلي" : app.mind.prefs.name).font(.headline)
                Text(state).font(.caption).foregroundStyle(Color.soft).lineLimit(1)
            }.accessibilityElement(children: .combine)
            Spacer(minLength: 4)
            IconButton(icon: "square.and.pencil", label: "محادثة جديدة") { app.newChat(); typing = true }
        }
        .padding(.horizontal, 8).frame(height: 54)
    }
    private var state: String {
        switch app.brain {
        case .ready: app.mind.prefs.autoWeb ? "داخل جهازك، ويتحرى عند الحاجة" : "داخل جهازك، بلا إنترنت"
        case .loading: "يستعد…"
        case .none: down.going.isEmpty ? "لم يُثبّت عقل بعد" : "ينزل العقل…"
        case .failed: "لم يعمل العقل"
        }
    }

    private var start: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("تفضل، وش في بالك؟").font(.system(size: 30, weight: .bold)).padding(.top, 36)
                if app.brain == .none || app.brain != .ready && app.brain != .loading { BrainNotice() }
                if app.brain == .ready, app.due {
                    Button { app.tab = 4 } label: { HStack(spacing: 12) { Image(systemName: "square.and.arrow.up").foregroundStyle(Color.accent); Text(app.outAt == nil ? "احفظ نسخة من مخي خارج الجوال" : "مر أسبوع على آخر نسخة من مخي").multilineTextAlignment(.leading); Spacer(); Image(systemName: "chevron.forward").font(.footnote).foregroundStyle(Color.soft) }.panel(14) }.buttonStyle(.plain)
                }
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(ideas.enumerated()), id: \.offset) { i, t in
                        if i > 0 { Divider().overlay(Color.line) }
                        Button { text = t.1; typing = true } label: {
                            HStack(spacing: 14) { Image(systemName: t.0).foregroundStyle(Color.accent).frame(width: 24); Text(t.1).multilineTextAlignment(.leading); Spacer() }
                                .padding(.vertical, 14).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                }.panel(16)
            }
            .padding(.horizontal, 18).frame(maxWidth: 680).frame(maxWidth: .infinity)
        }.scrollDismissesKeyboard(.interactively)
    }
    private let ideas = [("sun.max", "شو عندي اليوم؟"), ("bell", "ذكرني "), ("envelope", "لخص لي هذا الايميل: "), ("doc.richtext", "سو لي ملف وورد عن "), ("globe", "ابحث عن ")]

    private var talk: some View {
        ScrollViewReader { r in
            ScrollView {
                // رص مباشر غير كسول: الكسول مع التثبيت في الأسفل ولوحة المفاتيح قد يدخل في حساب لا ينتهي
                VStack(alignment: .leading, spacing: 20) {
                    if app.chat.msgs.count > shown { Button { shown += 40 } label: { Text("أظهر الأقدم").font(.subheadline.bold()).foregroundStyle(Color.accent).frame(maxWidth: .infinity, minHeight: 44) }.buttonStyle(.plain) }
                    ForEach(app.chat.msgs.suffix(shown)) { m in MessageView(m: m, last: m.id == app.chat.msgs.last?.id) { panel = $0 } }
                    if app.busy {
                        if let l = app.live, !(l.text.isEmpty) { MessageView(m: l, last: true, live: true) { _ in } }
                        Status(text: app.status, thought: app.live?.text.isEmpty == true ? app.live?.thought ?? "" : "")
                    }
                    Color.clear.frame(height: 1).id("end")
                }
                .padding(.horizontal, 18).padding(.vertical, 12).frame(maxWidth: 720).frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively).defaultScrollAnchor(.bottom)
            .onChange(of: app.chat.msgs.count) { _, _ in r.scrollTo("end", anchor: .bottom) }
            .onChange(of: app.chat.id) { _, _ in shown = 40; r.scrollTo("end", anchor: .bottom) }
        }
    }

    private var composer: some View {
        VStack(spacing: 8) {
            if !app.chat.pins.isEmpty || app.chat.skill != nil {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        if let s = app.mind.skills.first(where: { $0.id == app.chat.skill }) { chip("wand.and.stars", s.name) { app.chat.skill = nil } }
                        ForEach(app.mind.docs.filter { app.chat.pins.contains($0.id) }) { d in chip("doc.text", d.name) { app.chat.pins.removeAll { $0 == d.id } } }
                    }.padding(.horizontal, 4)
                }
            }
            VStack(spacing: 2) {
                TextField("اكتب أو تحدث بلوحة المفاتيح", text: $text, axis: .vertical).lineLimit(1...7).focused($typing).padding(.horizontal, 14).padding(.top, 12).accessibilityLabel("رسالتك")
                HStack(spacing: 0) {
                    IconButton(icon: "plus", label: "أضف ملفاً أو مهارة") { typing = false; panel = .plus }
                    IconButton(icon: "globe", label: "ابحث في الإنترنت لهذه الرسالة", on: app.web) { app.web.toggle(); if app.web { app.toast = "سأبحث في الإنترنت لهذه الرسالة فقط" } }
                    IconButton(icon: "brain", label: "فكر بعمق قبل الجواب", on: app.think) { app.think.toggle(); if app.think { app.toast = "سأفكر أكثر قبل الجواب، ويأخذ وقتاً أطول" } }
                    IconButton(icon: "bolt", label: "اسأل الأقوى لهذه الرسالة", on: app.strong) { if app.friends.contains(where: { $0.on && $0.ready }) { app.strong.toggle(); if app.strong { app.toast = "سؤالك وكلام هذه المحادثة يروح للذكاء الأقوى، بدون ذاكرتك وملفاتك" } } else { typing = false; app.toast = "شغّل ذكاءً واحداً أولاً"; app.tab = 4 } }
                    Spacer()
                    if app.busy { round("stop.fill", "أوقف") { app.halt() } }
                    else { round("arrow.up", "أرسل") { let t = text; guard app.brain == .ready || app.strong else { app.toast = app.brain == .loading ? "العقل يستعد، لحظات" : "ثبّت عقلاً أولاً من تبويب العقل"; return }; text = ""; app.send(t) }.disabled(empty).opacity(empty ? 0.35 : 1) }
                }.padding(.horizontal, 4).padding(.bottom, 4)
            }
            .background(Color.card, in: .rect(cornerRadius: 24)).overlay(RoundedRectangle(cornerRadius: 24).stroke(Color.line))
        }
        .padding(.horizontal, 12).padding(.bottom, 8).padding(.top, 4).frame(maxWidth: 744).frame(maxWidth: .infinity)
    }
    private var empty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private func round(_ i: String, _ l: String, _ a: @escaping () -> Void) -> some View {
        Button(action: a) { Image(systemName: i).font(.system(size: 17, weight: .bold)).foregroundStyle(.white).frame(width: 40, height: 40).background(Color.solid, in: .circle).frame(width: 44, height: 44) }.buttonStyle(.plain).accessibilityLabel(l)
    }
    private func chip(_ i: String, _ t: String, _ x: @escaping () -> Void) -> some View {
        Button(action: x) { HStack(spacing: 6) { Image(systemName: i); Text(t).lineLimit(1); Image(systemName: "xmark").font(.caption2.bold()) }.font(.footnote.weight(.medium)).padding(.horizontal, 12).frame(height: 34).background(Color.line, in: .capsule) }
            .buttonStyle(.plain).accessibilityLabel("أزل \(t)")
    }
    private func attach(_ u: URL, _ d: Data) { app.keep(u, d) { app.chat.pins.append($0.id) } }

    @ViewBuilder private func sheet(_ p: Panel) -> some View {
        switch p {
        case .list: ChatList { panel = nil }
        case .plus:
            Sheet(title: "أضف للمحادثة") {
                row("doc.text", "ملف", "يقرأه ويجاوبك منه") { panel = .file }
                row("photo", "صورة فيها نص", "يقرأ المكتوب فيها") { panel = nil; pickPhoto = true }
                row("wand.and.stars", "مهارة", "يلتزم بها في هذه المحادثة") { panel = .skill }
            }.presentationDetents([.height(340)])
        case .file: FilePicker { u in if let d = try? Data(contentsOf: u) { attach(u, d) } }.ignoresSafeArea()
        case .skill:
            Sheet(title: "اختر مهارة") {
                ForEach(app.mind.skills.filter(\.on)) { s in row("wand.and.stars", s.name, s.about) { app.chat.skill = s.id; panel = nil } }
            }
        case .fix(let m): FixSheet(m: m)
        case .sources(let m):
            Sheet(title: "المصادر") {
                ForEach(Array(m.sources.enumerated()), id: \.offset) { i, s in
                    let n = m.sources[...i].filter { $0.url.hasPrefix("http") }.count
                    if s.url.hasPrefix("chat:") {
                        Button { panel = nil; app.openChat(String(s.url.dropFirst(5))) } label: { HStack(spacing: 12) { Image(systemName: "bubble.left.and.text.bubble.right").foregroundStyle(Color.accent); Text(s.title).multilineTextAlignment(.leading); Spacer(); Text("محادثة").font(.footnote).foregroundStyle(Color.soft) }.panel(14) }.buttonStyle(.plain)
                    } else if s.url.hasPrefix("ai:") {
                        HStack(spacing: 12) { Image(systemName: "sparkles").foregroundStyle(Color.accent); Text(s.title); Spacer(); Text("رأي، ليس مصدراً").font(.footnote).foregroundStyle(Color.soft) }.panel(14)
                    } else if let u = URL(string: s.url), !s.url.isEmpty {
                        Link(destination: u) { HStack(alignment: .top, spacing: 12) { Text("\(n)").font(.headline).foregroundStyle(Color.accent); VStack(alignment: .leading, spacing: 3) { Text(s.title).multilineTextAlignment(.leading); Text((u.host ?? "") + (Web.trust(s.url) == 3 ? "، مصدر رسمي" : Web.trust(s.url) == 2 ? "، مصدر موثوق" : "")).font(.footnote).foregroundStyle(Web.trust(s.url) >= 2 ? Color.good : .soft) }; Spacer() } }.panel(14)
                    } else { HStack(spacing: 12) { Image(systemName: "doc.text").foregroundStyle(Color.accent); Text(s.title); Spacer(); Text("من ذاكرتك").font(.footnote).foregroundStyle(Color.soft) }.panel(14) }
                }
            }
        case .thought(let m): Sheet(title: "كيف فكر") { Rich(text: m.thought) }
        case .more(let m):
            Sheet(title: "ماذا أفعل بهذا الرد؟") {
                if app.friends.contains(where: { $0.on && $0.ready }) {
                    row("bolt", "اسأل الأقوى", "يعيد سؤالك عند ذكاء كبير لتقارن الجوابين") { panel = nil; app.stronger(m) }
                    row("person.2", "اختر من تسأل", "كل الذكاءات التي ربطتها") { panel = .who(m) }
                }
                row("safari", "افتح سؤالك في صفحة رسمية", "شات جي بي تي أو جيميناي، بلا مفتاح ولا حساب") { panel = .pages(m) }
                row("doc.richtext", "ملف وورد", "تقدر تعدله بعدين") { file(m, .word) }
                row("rectangle.on.rectangle", "عرض باوربوينت", "كل عنوان يصير شريحة") { file(m, .slides) }
                row("doc", "ملف للطباعة", "صفحات جاهزة للإرسال") { file(m, .pdf) }
                row("checklist", "سجّل المتابعات", "يستخرج المهام والمواعيد وينبهك") { panel = nil; app.track(m) }
                row("square.and.arrow.up", "مشاركة النص", "") { panel = .share(ShareItem(value: m.text)) }
                if !m.thought.isEmpty { row("brain", "كيف فكر", "") { panel = .thought(m) } }
            }
        case .who(let m):
            Sheet(title: "من تسأل؟") {
                ForEach(app.friends.filter { $0.on && $0.ready }) { f in row("bolt", f.name, f.group ?? "") { panel = nil; app.stronger(m, f.id) } }
            }
        case .pages(let m):
            Sheet(title: "افتحه في") {
                let q = app.question(m), e = q.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
                Text("يُنسخ سؤالك. إذا لم يظهر في الصفحة فالصقه. لجواب أعجبك: انسخه وارجع وقل «تذكر أن…».").font(.subheadline).foregroundStyle(Color.soft)
                row("bubble.left", "شات جي بي تي", "") { go("https://chatgpt.com/?q=" + e, q) }
                row("sparkles", "جيميناي", "") { go("https://gemini.google.com/app", q) }
                row("magnifyingglass", "بيربلكسيتي", "يجيب مع مصادره") { go("https://www.perplexity.ai/search?q=" + e, q) }
            }
        case .share(let s): ShareSheet(value: s.value).presentationDetents([.medium, .large])
        }
    }
    private func go(_ u: String, _ q: String) { UIPasteboard.general.string = q; panel = nil; if let u = URL(string: u) { UIApplication.shared.open(u) } }
    private func file(_ m: Msg, _ k: Ask.File) { if let u = app.export(m, k) { panel = .share(ShareItem(value: u)) } else { panel = nil } }
    private func row(_ i: String, _ t: String, _ a: String, _ go: @escaping () -> Void) -> some View {
        Button(action: go) { HStack(spacing: 14) { Image(systemName: i).font(.title3).foregroundStyle(Color.accent).frame(width: 30); VStack(alignment: .leading, spacing: 2) { Text(t).font(.headline); if !a.isEmpty { Text(a).font(.footnote).foregroundStyle(Color.soft).lineLimit(2).multilineTextAlignment(.leading) } }; Spacer() }.panel(14) }.buttonStyle(.plain)
    }
}

/// حالة العمل الجاري
struct Status: View {
    let text: String, thought: String
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var on = false
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Circle().fill(Color.accent).frame(width: 10, height: 10).scaleEffect(on ? 1 : 0.55).opacity(on ? 1 : 0.5)
                Text(text.isEmpty ? "لحظة…" : text).font(.subheadline).foregroundStyle(Color.soft).lineLimit(2)
            }
            if text.hasPrefix("بيدور") { // شكل النتائج قبل وصولها
                VStack(alignment: .leading, spacing: 10) { ForEach([0.92, 0.7, 0.82], id: \.self) { w in
                    GeometryReader { g in RoundedRectangle(cornerRadius: 7).fill(Color.card).frame(width: g.size.width * w) }.frame(height: 18)
                } }.opacity(on ? 1 : 0.5).accessibilityHidden(true)
            }
            if !thought.isEmpty { Text(thought.suffix(220)).font(.footnote).foregroundStyle(Color.soft).lineLimit(3).frame(maxWidth: .infinity, alignment: .leading) }
        }
        .onAppear { if !still { withAnimation(.easeInOut(duration: 0.7).repeatForever()) { on = true } } else { on = true } }
    }
}

struct MessageView: View {
    @EnvironmentObject private var app: AppModel
    @ObservedObject private var voice = Voice.shared
    let m: Msg, last: Bool
    var live = false
    let open: (ChatView.Panel) -> Void
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if m.mine {
                HStack { Spacer(minLength: 48); Text(m.text).foregroundStyle(.white).padding(.horizontal, 16).padding(.vertical, 11).background(Color.mine, in: .rect(cornerRadius: 20)) }
            } else {
                if let b = m.by, !b.isEmpty { Label("جواب \(b)", systemImage: "bolt.fill").font(.footnote.weight(.medium)).foregroundStyle(Color.accent) }
                if let s = m.skill { Label(s, systemImage: "wand.and.stars").font(.footnote.weight(.medium)).foregroundStyle(Color.accent) }
                if m.text.isEmpty { Text("توقف قبل أن يكتب.").foregroundStyle(Color.soft) } else { Rich(text: m.text) }
                if !live {
                    if m.cut && last { Button { m.text.isEmpty ? app.redo(m) : app.more(m) } label: { Text(m.text.isEmpty ? "أجب الآن" : "أكمل الجواب").font(.subheadline.bold()).foregroundStyle(Color.accent).padding(.horizontal, 16).frame(height: 40).overlay(Capsule().stroke(Color.accent)) }.buttonStyle(.plain) }
                    if !m.cut, m.text.contains("title:"), let s = SkillFile.inside(m.text) {
                        let have = app.mind.skills.contains { $0.id == s.id && $0.body == s.body }
                        Button { app.teach(s) } label: { Label(have ? "مضافة لمهاراتي" : "أضفها لمهاراتي", systemImage: have ? "checkmark" : "wand.and.stars").font(.subheadline.bold()).foregroundStyle(.white).padding(.horizontal, 18).frame(height: 44).background(Color.solid.opacity(have ? 0.5 : 1), in: .capsule) }.buttonStyle(.plain).disabled(have)
                    }
                    if last, !m.text.isEmpty, !m.cut { quick }
                    if let t = m.todos, !t.isEmpty { Button { app.tab = 1 } label: { Label("في المتابعات: \(t.count)", systemImage: "checklist").font(.footnote.bold()).foregroundStyle(Color.good).frame(minHeight: 32) }.buttonStyle(.plain) }
                    if !m.text.isEmpty { actions }
                }
            }
            if let t = m.learnedText {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.good)
                    Text("حفظت: \(t)").font(.footnote).frame(maxWidth: .infinity, alignment: .leading)
                    Button { app.forget(m) } label: { Text("تراجع").font(.footnote.bold()).foregroundStyle(Color.accent).frame(minWidth: 44, minHeight: 28) }.buttonStyle(.plain)
                }.panel(12)
            }
        }
    }
    /// الخطوة المتوقعة بعد هذا الرد
    @ViewBuilder private var quick: some View {
        let q = app.chat.msgs.last { $0.mine }?.text ?? "", k = Ask.file(q)
        if k != nil || ["مرتب المستندات", "صانع العروض", "ملخص الإيميلات"].contains(m.skill ?? "") {
            HStack(spacing: 8) {
                if m.skill == "ملخص الإيميلات" { if m.todos == nil { big("سجّل المتابعات", "checklist") { app.track(m) } }; big("اكتب الرد", "arrowshape.turn.up.backward") { app.send("اكتب رد على الايميل") } }
                else {
                    let f: Ask.File = k ?? (m.skill == "صانع العروض" ? .slides : .word)
                    big(f == .slides ? "افتحه باوربوينت" : f == .word ? "افتحه وورد" : "ملف للطباعة", "doc.richtext") { if let u = app.export(m, f) { open(.share(ShareItem(value: u))) } }
                }
            }
        }
    }
    private func big(_ t: String, _ i: String, _ a: @escaping () -> Void) -> some View {
        Button(action: a) { Label(t, systemImage: i).font(.subheadline.bold()).foregroundStyle(.white).padding(.horizontal, 16).frame(height: 44).background(Color.solid, in: .capsule) }.buttonStyle(.plain)
    }
    private var actions: some View {
        HStack(spacing: 2) {
            act(copied ? "checkmark" : "doc.on.doc", "نسخ") { UIPasteboard.general.string = m.text; copied = true; Task { try? await Task.sleep(for: .seconds(1.5)); copied = false } }
            act(voice.reading == m.id ? "stop.circle" : "speaker.wave.2", "استماع") { voice.toggle(m) }
            act("arrow.clockwise", "أعد الجواب") { app.redo(m) }
            act("ellipsis.circle", "المزيد: ملف وورد أو عرض أو متابعات") { open(.more(m)) }
            Spacer(minLength: 0)
            if !m.sources.isEmpty { small("المصادر \(m.sources.count)") { open(.sources(m)) } }
            small("صحّح") { open(.fix(m)) }
        }.padding(.horizontal, -8)
    }
    private func act(_ i: String, _ l: String, _ a: @escaping () -> Void) -> some View {
        Button(action: a) { Image(systemName: i).font(.system(size: 15, weight: .medium)).foregroundStyle(Color.soft).frame(width: 38, height: 40).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel(l)
    }
    private func small(_ t: String, _ a: @escaping () -> Void) -> some View {
        Button(action: a) { Text(t).font(.footnote.weight(.semibold)).foregroundStyle(Color.accent).padding(.horizontal, 8).frame(height: 40).contentShape(Rectangle()) }.buttonStyle(.plain)
    }
}

/// عرض النص المنسق: عناوين ونقاط وأرقام وكود
struct Rich: View {
    let text: String
    private func item(_ n: String, _ t: String) -> some View { HStack(alignment: .firstTextBaseline, spacing: 8) { Text(n).fontWeight(.semibold).foregroundStyle(Color.accent).frame(minWidth: 16, alignment: .leading); Text(inline(t)).lineSpacing(5) } }
    private func inline(_ s: String) -> AttributedString { (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(s) }
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            ForEach(Array(Block.parse(text).enumerated()), id: \.offset) { _, b in
                switch b {
                case .head(let n, let t): Text(inline(t)).font(n == 1 ? .title3.bold() : .headline).padding(.top, 5)
                case .para(let t): Text(inline(t)).lineSpacing(5)
                case .bullet(let t): item("•", t)
                case .number(let n, let t): item("\(n)", t)
                case .quote(let t): Text(inline(t)).foregroundStyle(Color.soft).padding(.leading, 12)
                case .table(let rows):
                    ScrollView(.horizontal, showsIndicators: false) {
                        Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 8) {
                            ForEach(Array(rows.enumerated()), id: \.offset) { k, r in
                                GridRow { ForEach(Array(r.enumerated()), id: \.offset) { _, c in Text(inline(c)).font(k == 0 ? .subheadline.bold() : .subheadline).frame(maxWidth: 190, alignment: .leading) } }
                                if k == 0 { Divider() }
                            }
                        }.padding(14)
                    }.background(Color.card, in: .rect(cornerRadius: 14))
                case .code(let t):
                    VStack(alignment: .leading, spacing: 6) {
                        Text(t).font(.system(.footnote, design: .monospaced)).frame(maxWidth: .infinity, alignment: .leading).environment(\.layoutDirection, .leftToRight)
                        Button { UIPasteboard.general.string = t; AppModel.shared.toast = "نسخت النص" } label: { Label("انسخ", systemImage: "doc.on.doc").font(.footnote.bold()).foregroundStyle(Color.accent).frame(height: 30) }.buttonStyle(.plain)
                    }.panel(14)
                }
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct FixSheet: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss
    let m: Msg
    @State private var right = ""
    var body: some View {
        Sheet(title: "وش الصحيح؟") {
            Text("اكتب المعلومة الصحيحة أو الطريقة اللي تبيها. أحفظها وألتزم بها، وأعيد الجواب.").foregroundStyle(Color.soft)
            Field(title: "", hint: "الصحيح هو…", text: $right, lines: 3...8)
            MainButton(title: "احفظ وأعد الجواب") { let t = right.trimmingCharacters(in: .whitespacesAndNewlines); guard !t.isEmpty else { return }; dismiss(); app.fix(m, t) }
        }.presentationDetents([.medium, .large])
    }
}

struct ChatList: View {
    @EnvironmentObject private var app: AppModel
    let close: () -> Void
    @State private var q = ""
    @State private var gone: Chat?
    var body: some View {
        let list = q.isEmpty ? app.chats : app.chats.filter { c in let f = Arabic.fold(q); return Arabic.fold(c.title).contains(f) || c.msgs.contains { Arabic.fold($0.text).contains(f) } }
        Sheet(title: "المحادثات") {
            Field(title: "", hint: "ابحث في محادثاتك", text: $q)
            if list.isEmpty { Empty(icon: "bubble.left", title: q.isEmpty ? "لا محادثات بعد" : "لا نتائج", text: q.isEmpty ? "كل محادثة تبدأها تُحفظ هنا في جهازك." : "جرب كلمة أخرى.") }
            LazyVStack(spacing: 10) {
                ForEach(list) { c in
                    HStack(spacing: 8) {
                        Button { app.show(c); close() } label: {
                            VStack(alignment: .leading, spacing: 3) { Text(c.title).font(.body.weight(.medium)).lineLimit(2).multilineTextAlignment(.leading); Text(c.at, format: .dateTime.day().month().hour().minute()).font(.footnote).foregroundStyle(Color.soft) }
                                .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                        IconButton(icon: "trash", label: "احذف", size: 15) { gone = c }
                    }.panel(12)
                }
            }
        }
        .alert("حذف المحادثة؟", isPresented: Binding(get: { gone != nil }, set: { if !$0 { gone = nil } })) {
            Button("احذف وأبقِ الخلاصة") { if let g = gone { app.deleteKeeping(g) } }; Button("احذف كل شيء", role: .destructive) { if let g = gone { app.mind.digests.removeAll { $0.chat == g.id }; app.delete(g) } }; Button("إلغاء", role: .cancel) {}
        } message: { Text("الخلاصة تخليه يتذكر الموضوع إذا رجعت له.") }
    }
}
