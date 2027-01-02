import Foundation
import llama
setvbuf(stdout, nil, _IOLBF, 0)
var bad = 0
func ok(_ c: Bool, _ n: String) { if !c { bad += 1; print("FAIL \(n)") } }
let args = CommandLine.arguments, here = args[1]

// المنطق
ok(Ask.wantsWeb("ابحث اونلاين عن سعر الذهب") && Ask.wantsWeb("ابحث عن مباراة الشارقة") && Ask.wantsWeb("ممكن تدور لي في النت عن مطعم دور"), "web yes")
ok(!Ask.wantsWeb("ابحث في ذاكرتي عن اسم المدير") && !Ask.wantsWeb("كيف حالك") && !Ask.wantsWeb("اكتب بحث عن المغناطيس للمدرسة"), "web no")
ok(Ask.remember("تذكر أن اجتماعي كل أحد الساعة 9") == "اجتماعي كل أحد الساعة 9", "remember")
ok(Ask.remember("احفظ عندك: رقم المكتب 5") == "رقم المكتب 5", "remember2")
ok(Ask.remember("تذكر اني احب القهوة") == "أنا احب القهوة", "remember3 \(Ask.remember("تذكر اني احب القهوة") ?? "-")")
ok(Ask.remember("هل تتذكر الفيلم") == nil, "remember no")
ok(Ask.fix("غلط، الصحيح أن الفرع في كلباء") == "الفرع في كلباء", "fix \(Ask.fix("غلط، الصحيح أن الفرع في كلباء") ?? "-")")
ok(Ask.fix("ما الصحيح في هذا") == nil && Ask.fix("خطأي كبير اليوم") == nil, "fix no")
ok(Ask.bare("ابحث اونلاين عن سعر الذهب") == "سعر الذهب" && Ask.bare("ابحث لي في النت عن مطعم") == "مطعم" && Ask.bare("ابحث عن الشارقة") == "الشارقة", "bare \(Ask.bare("ابحث لي في النت عن مطعم"))")
// النسخة الاحتياطية
do {
    var a = Mind(); a.skills = skills; a.skills[0].on = false; a.skills[1].builtin = false; a.skills[1].body = "معدلة"
    a.facts = [Fact(text: "أ"), Fact(kind: .fix, text: "ب")]; a.docs = [Doc(name: "كبير", text: String(repeating: "نص ", count: 200_000)), Doc(name: "صغير", text: "نص")]
    var c = Chat(msgs: [Msg(mine: true, text: "سؤال", extra: "زيادة")]); c.title = "ت"
    let s = Snapshot(mind: a, chats: [c]), r = Snapshot.read(s.data!)!
    ok(r.mind == a && r.chats[0].msgs[0].extra.isEmpty && r.chats[0].msgs[0].text == "سؤال", "snapshot")
    ok(Snapshot.read(try! JSONEncoder().encode(a))?.mind.facts.count == 2 && Snapshot.read(Data("x".utf8)) == nil, "old backup")
    let old = #"{"facts":[],"docs":[],"skills":[{"id":"x","name":"n","about":"","words":[],"body":"b","on":true,"builtin":false}],"prefs":{}}"#
    ok(Snapshot.read(Data(old.utf8))?.mind.skills.count == 1, "1.0 skills")
    let f = s.fit(300_000)!; let fr = Snapshot.read(f.0)!; ok(!f.1 && fr.mind.facts.count == 2 && fr.mind.docs.map(\.name) == ["صغير"], "fit")
    var b = Mind(); b.skills = skills; let n = b.merge(r.mind)
    ok(n == 5 && !b.skills[0].on && b.skills[1].body == "معدلة" && b.merge(r.mind) == 0 && b.facts.count == 2, "merge \(n)")
    let fence = "```\n---\ntitle: دعوات\nwords: دعوة رسمية\n---\nاكتب دعوة قصيرة بأسلوب محترم.\n```"
    ok(SkillFile.parse(fence, file: "x.md")?.name == "دعوات" && SkillFile.parse(fence, file: "x.md")?.body.contains("```") == false, "fence")
}
ok(Arabic.digits("٢٠٢٧ ١٢٫٥٪") == "2027 12.5%", "digits")
let fm = FileManager.default
let skills = try! fm.contentsOfDirectory(atPath: here + "/Resources/skills").sorted().compactMap { f -> Skill? in
    var s = SkillFile.load(fm.contents(atPath: here + "/Resources/skills/" + f)!, file: f).first; s?.builtin = true; return s }
ok(skills.count == 38 && skills.allSatisfy { !$0.name.isEmpty && !$0.words.isEmpty && !$0.about.isEmpty }, "skills \(skills.count)")
for (q, n) in [("اكتب لي خبر صحفي عن زيارة مدرسة", "كاتب الأخبار"), ("ابي سيناريو ريلز عن القراءة", "سيناريو ريلز"), ("ترجم هذه الجملة للانجليزي", "المترجم"), ("لخص لي هذا", "الملخص"), ("لمبة المكينة شغالة", "مشخّص السيارات"), ("دقق النص التالي", "المدقق اللغوي"), ("أعد صياغة هذا النص", "محرر الفصحى"), ("أعرب الجملة", "معلم النحو"), ("شكّل لي هذا النص", "مشكّل النصوص"), ("راجع الترجمة هذي", "مراجع الترجمة"), ("اكتب تعليق صوتي لفيديو دقيقة", "كاتب التعليق الصوتي"), ("جهز اسئلة مقابلة مع ولي أمر", "محاور المقابلات"), ("سو لي خطة حملة عن القراءة", "مخطط المحتوى والحملات"), ("عندي موظف يتأخر كل يوم", "مستشار الإدارة"), ("اكتب اهداف سنوية للقسم", "الأهداف والمؤشرات"), ("اعرضها على المجلس", "مجلس المستشارين"), ("ابي اطور نفسي في الإخراج", "مدرب التطوير الذاتي"), ("وصلتني رسالة تقول البنك يوزع فلوس", "كاشف الشائعات"), ("حولها لمهارة", "صانع المهارات"), ("كود عطل يظهر في السيارة", "مشخّص السيارات"), ("اكتب مقترح لشراء كاميرات", "كاتب التقارير والعروض"), ("عندي 5 كراسي ونحو 20 ضيف", ""), ("كم عمر الشمس", ""), ("كيف حالك اليوم", "")] {
    ok((Ask.skill(skills, for: q)?.name ?? "") == n, "skill \(q) -> \(Ask.skill(skills, for: q)?.name ?? "-")") }
let madina = Doc(name: "مرجع المدينة", text: String(decoding: fm.contents(atPath: here + "/Resources/madina.md")!, as: UTF8.self))
let ch = Chunks.cut(madina.text), ix = Index(ch)
for (q, n) in [("متى تأسس مركز التدخل المبكر", "1992"), ("كم عدد المستفيدين في الوفاء", "320"), ("من هي رئيس المدينة", "جميلة")] { let h = ix.find(q, top: 4, cover: 0.45); ok(h.contains { ch[$0.at].contains(n) }, "find \(q) \(h.count)") }
ok(ix.find("وش رايك نطبخ كبسة اليوم", top: 4, cover: 0.45).isEmpty, "find none")
if args.count > 3, let z = Zip(fm.contents(atPath: args[3])!) { ok(z.names.count >= 2 && String(decoding: z.read("s/SKILL.md") ?? Data(), as: UTF8.self).contains("name"), "zip"); ok(SkillFile.load(fm.contents(atPath: args[3])!, file: "x.skill").count == 1, "zip skill") }
ok(Form.gemma4.split("<|channel>thought\nفكر<channel|>جواب", think: true).answer == "جواب", "split")
ok(Engine.looping(String(repeating: "هذا نص يتكرر كثيرا ", count: 12)), "loop")

// البحث الحقيقي
let sem = DispatchSemaphore(value: 0)
Task {
    for q in ["سعر الذهب اليوم في الإمارات", "نادي الشارقة آخر الأخبار", "iPhone 18 Pro battery"] {
        let f = await Web.search(q); print("\n=== \(f.log)"); print(f.notes.prefix(700)) }
    if args.count > 2, fm.fileExists(atPath: args[2]) { await talk() }
    sem.signal()
}
func talk() async {
    ggml_backend_load_all_from_path(ProcessInfo.processInfo.environment["LIB"] ?? "")
    let e = Engine()
    do { let t = Date(); try await e.load(args[2], context: 8192, gpu: false); print("LOADED \(e.form) \(e.limit) \(Int(Date().timeIntervalSince(t)))s") } catch { print("FAIL load \(error) \(Engine.errors)"); bad += 1; return }
    let t = Talk(engine: e); var mind = Mind(); mind.skills = skills; mind.docs = [madina]
    mind.facts = [Fact(text: "اسم صاحبي عبدالعزيز، رئيس مركز الإنتاج الإعلامي في مدينة الشارقة للخدمات الإنسانية")]
    var chat = Chat()
    func send(_ q: String, web: Bool = false, think: Bool = false) async -> Msg {
        let t0 = Date()
        if let r = Ask.remember(q) { mind.facts.append(Fact(text: r)) }
        if let f = Ask.fix(q) { mind.facts.append(Fact(kind: .fix, text: f, about: chat.msgs.dropLast().last { $0.mine }?.text ?? "")) }
        chat.msgs.append(Msg(mine: true, text: q))
        let p = await t.plan(chat, mind: mind, web: web || Ask.wantsWeb(q)) { _ in }
        chat.msgs[chat.msgs.count - 1].extra = p.extra
        do {
            let (m, o) = try await t.answer(chat, mind: mind, think: think) { _, _, _ in }
            chat.msgs.append(m)
            print("\n### \(q)\n[مهارة \(p.skill?.name ?? "-") | مصادر \(p.sources.map(\.title)) | \(Int(Date().timeIntervalSince(t0)))s \(o.tokens)t \(String(format: "%.1f", o.speed))/s cut=\(m.cut)]\n\(m.text)")
            if !m.thought.isEmpty { print("(فكر \(m.thought.count): \(m.thought.prefix(500)))") }
            if !p.log.isEmpty { print(p.log) }
            if let l = await t.learn(chat, mind: mind) { print(">>> تعلم: \(l)"); mind.facts.append(Fact(text: l, auto: true)) }
            return m
        } catch { print("FAIL \(q) \(error.localizedDescription) \(Engine.errors)"); bad += 1; return Msg(mine: false, text: "") }
    }
    for q in ["صحح لي: اعلنت المدينه عن اطلاق مبادرة جديده يشارك فيها المتطوعين و الاهالي",
              "اعد صياغة النص: تم القيام بتنظيم ورشة عمل من قبل مركز التدخل المبكر وذلك من خلال التعاون مع الأهالي بشكل كبير",
              "ترجم للانجليزي: نظّم مركز الإنتاج الإعلامي ورشة تصوير للأشخاص ذوي الإعاقة بمشاركة 25 متدرباً",
              "عندي موظف ممتاز بس يتأخر عن التسليم كل مرة، كيف أكلمه؟",
              "اكتب تعليق صوتي 30 ثانية عن يوم في مدرسة للأطفال",
              "اعرضها على المجلس: أشتري كاميرا جديدة للمركز أو أصلح القديمة؟",
              "شكل النص: زار الطلاب المتحف صباح اليوم",
              "وصلتني رسالة تقول البنك المركزي يوزع 5000 درهم وفيها رابط",
              "ابي اصنع مهارة جديدة: كل ما أعطيك اسم فعالية تكتب لي رسالة شكر للمتطوعين قصيرة وفيها اسم الفعالية",
              "ابي اطور نفسي في الإخراج خلال شهر"] { chat = Chat(); let m = await send(q)
        if q.contains("اصنع مهارة") { let i = m.text.range(of: "```"), j = m.text.range(of: "```", options: .backwards)
            if let i, let j, i.lowerBound < j.lowerBound { ok(SkillFile.parse(String(m.text[i.lowerBound..<j.upperBound]), file: "x.md")?.words.isEmpty == false, "made skill") } else { ok(false, "made skill fence") } } }
    chat = Chat()
    // مقاطعة ثم إكمال
    chat = Chat(); chat.msgs = [Msg(mine: true, text: "اكتب قصة قصيرة عن بحار من خورفكان")]
    DispatchQueue.global().asyncAfter(deadline: .now() + 7) { e.stop.on = true }
    if let (m, o) = try? await t.answer(chat, mind: mind, think: false, each: { _, _, _ in }) {
        print("\nSTOP \(o.stopped) \(m.text.suffix(80))")
        e.stop.on = false
        if let (m2, _) = try? await t.answer(chat, mind: mind, think: false, prefill: m.text, each: { _, _, _ in }) { print("CONT \(m2.text.dropFirst(max(0, m.text.count - 40)).prefix(200))"); ok(m2.text.hasPrefix(m.text), "continue") }
    }
    await e.unload()
}
sem.wait()
ok(Arabic.clean("\\#وسم ٥") == "#وسم 5", "clean")
print("\nDONE bad=\(bad)"); exit(bad == 0 ? 0 : 1)
