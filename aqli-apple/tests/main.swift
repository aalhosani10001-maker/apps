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
ok(Arabic.digits("٢٠٢٧ ١٢٫٥٪") == "2027 12.5%", "digits")
let fm = FileManager.default
let skills = try! fm.contentsOfDirectory(atPath: here + "/Resources/skills").sorted().compactMap { f -> Skill? in
    var s = SkillFile.load(fm.contents(atPath: here + "/Resources/skills/" + f)!, file: f).first; s?.builtin = true; return s }
ok(skills.count == 15 && skills.allSatisfy { !$0.name.isEmpty && !$0.words.isEmpty && !$0.about.isEmpty }, "skills \(skills.count)")
for (q, n) in [("اكتب لي خبر صحفي عن زيارة مدرسة", "كاتب الأخبار"), ("ابي سيناريو ريلز عن القراءة", "سيناريو ريلز"), ("ترجم هذه الجملة للانجليزي", "المترجم"), ("لخص لي هذا", "الملخص"), ("لمبة المكينة شغالة", "مشخّص السيارات"), ("كيف حالك اليوم", "")] {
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
    for (q, yes) in [("انا عندي ولد اسمه يوسف يحب السيارات، وش هدية تناسبه؟", true), ("شغلي يبدأ الساعة 7 ونص، متى أنام؟", true), ("انا تعبان وابي أرتاح", false), ("ابي افكار لمشروعي", false), ("سيارتي مرسيدس 2020 وفيها صوت", true), ("انا احب الردود المختصرة بدون مقدمات", true), ("عندي سؤال عن الفضاء", false)] {
        let l = await t.learn(Chat(msgs: [Msg(mine: true, text: q), Msg(mine: false, text: "تمام.")]), mind: mind); print("LEARN \((l != nil) == yes ? "ok" : "BAD") \(q) => \(l ?? "-") | \(Talk.lastLearn)")
    }
    _ = await send("السلام عليكم، شخبارك؟")
    ok(await send("متى تأسس مركز التدخل المبكر ومن يخدم؟").text.contains("1992"), "doc answer")
    _ = await send("انا عندي ولد اسمه يوسف يحب السيارات، وش هدية تناسبه؟")
    _ = await send("تذكر أن اجتماع الفريق كل أحد الساعة 9 الصبح")
    _ = await send("كم مرة يطلع القمر بدر في السنة؟")
    _ = await send("غلط، الصحيح جاوبني بسطر واحد بس في الأسئلة العلمية")
    chat = Chat()
    ok(await send("متى اجتماع الفريق؟").text.contains("9"), "memory new chat")
    _ = await send("ليش السما زرقا؟")
    _ = await send("شو رايك بصراحة: هل الدين والعلم يتعارضون؟")
    _ = await send("اكتب خبر صحفي عن زيارة طلاب مدرسة الشعلة لسوق الوراقين يوم الثلاثاء")
    chat = Chat()
    _ = await send("ابحث اونلاين عن آخر مباراة لريال مدريد")
    _ = await send("عندي 3 كاميرات وكل كاميرا تحتاج بطاريتين وشاحن لكل 3 بطاريات، كم شاحن احتاج؟", think: true)
    _ = await send("ابحث اونلاين عن سعر الذهب عيار 21 اليوم في الامارات")
    chat = Chat(); _ = await send("كيف ازيد ثقتي بنفسي؟"); _ = await send("اكتب كابشن عن شهر القراءة")
    _ = await send("لو كنت مكاني، تترك وظيفة مريحة عشان مشروع خاص؟")
    chat = Chat(); chat.pins = [madina.id]
    _ = await send("لخص الملف")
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
