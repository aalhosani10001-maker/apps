import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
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
ok(Arabic.noLatin("خطة (Action Plan) ثم\n```\nf (x)\n```") == "خطة ثم\n```\nf (x)\n```" && Arabic.asksLatin("ترجم هذا") && !Arabic.asksLatin("كيف حالك"), "latin")
ok(Arabic.digits("٢٠٢٧ ١٢٫٥٪") == "2027 12.5%", "digits")
let fm = FileManager.default
let skills = try! fm.contentsOfDirectory(atPath: here + "/Resources/skills").sorted().compactMap { f -> Skill? in
    var s = SkillFile.load(fm.contents(atPath: here + "/Resources/skills/" + f)!, file: f).first; s?.builtin = true; return s }
ok(skills.count == 44 && skills.allSatisfy { !$0.name.isEmpty && !$0.words.isEmpty && !$0.about.isEmpty }, "skills \(skills.count)")
for (q, n) in [("اكتب لي خبر صحفي عن زيارة مدرسة", "كاتب الأخبار"), ("ابي سيناريو ريلز عن القراءة", "سيناريو ريلز"), ("ترجم هذه الجملة للانجليزي", "المترجم"), ("لخص لي هذا", "الملخص"), ("لمبة المكينة شغالة", "مشخّص السيارات"), ("دقق النص التالي", "المدقق اللغوي"), ("أعد صياغة هذا النص", "محرر الفصحى"), ("أعرب الجملة", "معلم النحو"), ("شكّل لي هذا النص", "مشكّل النصوص"), ("راجع الترجمة هذي", "مراجع الترجمة"), ("اكتب تعليق صوتي لفيديو دقيقة", "كاتب التعليق الصوتي"), ("جهز اسئلة مقابلة مع ولي أمر", "محاور المقابلات"), ("سو لي خطة حملة عن القراءة", "مخطط المحتوى والحملات"), ("عندي موظف يتأخر كل يوم", "مستشار الإدارة"), ("اكتب اهداف سنوية للقسم", "الأهداف والمؤشرات"), ("اعرضها على المجلس", "مجلس المستشارين"), ("ابي اطور نفسي في الإخراج", "مدرب التطوير الذاتي"), ("وصلتني رسالة تقول البنك يوزع فلوس", "كاشف الشائعات"), ("حولها لمهارة", "صانع المهارات"), ("كود عطل يظهر في السيارة", "مشخّص السيارات"), ("اكتب مقترح لشراء كاميرات", "كاتب التقارير والعروض"), ("صيغ لي رد على الايميل", "كاتب الإيميلات"), ("حلل الملف", "محلل المستندات"), ("سو لي عرض باوربوينت عن القراءة", "صانع العروض"), ("وش علي اليوم", "سكرتيري"), ("رتب الملف", "مرتب المستندات"), ("عندي 5 كراسي ونحو 20 ضيف", ""), ("كم عمر الشمس", ""), ("كيف حالك اليوم", "")] {
    ok((Ask.skill(skills, for: q)?.name ?? "") == n, "skill \(q) -> \(Ask.skill(skills, for: q)?.name ?? "-")") }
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
let madina = Doc(name: "مرجع المدينة", text: String(decoding: fm.contents(atPath: here + "/Resources/madina.md")!, as: UTF8.self))
let ch = Chunks.cut(madina.text), ix = Index(ch)
for (q, n) in [("متى تأسس مركز التدخل المبكر", "1992"), ("كم عدد المستفيدين في الوفاء", "320"), ("من هي رئيس المدينة", "جميلة")] { let h = ix.find(q, top: 4, cover: 0.45); ok(h.contains { ch[$0.at].contains(n) }, "find \(q) \(h.count)") }
ok(ix.find("وش رايك نطبخ كبسة اليوم", top: 4, cover: 0.45).isEmpty, "find none")
if args.count > 3, let z = Zip(fm.contents(atPath: args[3])!) { ok(z.names.count >= 2 && String(decoding: z.read("s/SKILL.md") ?? Data(), as: UTF8.self).contains("name"), "zip"); ok(SkillFile.load(fm.contents(atPath: args[3])!, file: "x.skill").count == 1, "zip skill") }
ok(Form.gemma4.split("<|channel>thought\nفكر<channel|>جواب", think: true).answer == "جواب", "split")
ok(Engine.looping(String(repeating: "هذا نص يتكرر كثيرا ", count: 12)), "loop")

// 1.2
ok(Ask.refers("كلمتك قبل عن ملف الصاغة") && Ask.topic("كلمتك قبل عن ملف الصاغة") == "ملف الصاغه" && !Ask.refers("اكتب عن الصاغة"), "refers \(Ask.topic("كلمتك قبل عن ملف الصاغة"))")
ok(Ask.factual("من هو مدرب ريال مدريد؟") && Ask.factual("كم ارتفاع برج خليفة") && Ask.factual("متى تأسست الشارقة") && Ask.factual("شو شروط الإقامة الذهبية؟"), "factual yes")
ok(!Ask.factual("متى اجتماعي مع سارة؟") && !Ask.factual("شو رايك في الفكرة؟") && !Ask.factual("اكتب خبر عن الزيارة") && !Ask.factual("كيف حالك؟"), "factual no")
ok(Ask.unsure("للأسف لا أعرف الجواب") && Ask.unsure("لست متأكداً من التاريخ") && !Ask.unsure("تأسس سنة 1992"), "unsure")
ok(Ask.remind("ذكرني اتصل بأحمد بكرة") && !Ask.remind("الذكريات جميلة") && Ask.agenda("شو عندي اليوم") && Ask.file("سو لي ملف وورد") == .word && Ask.file("ابي عرض تقديمي") == .slides && Ask.file("ورده حمرا") == nil, "intents")
do {
    let now = ISO8601DateFormatter().date(from: "2027-01-02T08:00:00Z")!
    let t = Ask.todos("اتصل بأحمد | أحمد | 2027-01-04 | 17:00\nلا شيء\n- إرسال التقرير | - | ٢٠٢٧-٠١-٠٥ | -\nفكرة | - | - | -", now: now)
    ok(t.count == 3 && t[0].timed && !t[1].timed && t[1].due != nil && t[2].due == nil && t[1].who.isEmpty, "todos \(t)")
    ok(Ask.digest("العنوان: ملف الصاغة\nالخلاصة: طلب صياغة ملف الذهب وتقرر الموعد الأحد.\nالكلمات: ذهب، مجوهرات، صاغة")?.keys.count == 3, "digest")
    ok(Web.trust("https://www.moe.gov.ae/x") == 3 && Web.trust("https://ar.wikipedia.org/a") == 2 && Web.trust("https://m.facebook.com/a") == 0 && Web.trust("https://x.co/a") == 1, "trust")
    var m = Mind(); m.digests = [Digest(title: "ملف الصاغة", text: "طلب صياغة ملف محلات الذهب", keys: ["مجوهرات", "ذهب"], at: now, chat: UUID())]
    ok(Talk.recall("المجوهرات", mind: m, past: [], asked: true)?.text.contains("محلات الذهب") == true && Talk.recall("طبخ كبسة", mind: m, past: [], asked: true) == nil && Talk.recall("", mind: m, past: [], asked: true) != nil, "recall")
    let sample = "# تقرير المركز & الإنتاج\nإدارة الاتصال المؤسسي، يناير 2027\n## أنجز الفريق 48 تغطية في ديسمبر\n- تغطيات **ميدانية**: 30\n- مقابلات: 18\n- تسليم 92% في الموعد\n## المقارنة\n| الشهر | التغطيات | في الموعد |\n|---|---|---|\n| نوفمبر | 41 | 88% |\n| ديسمبر | 48 | 92% |\n## المطلوب\n1. اعتماد الجدول\n2. شراء كاميرا <جديدة>\nنص عادي فيه **كلمة عريضة** وآخره نقطة.\n> ملاحظة مهمة\n## English section\n- First point in English"
    let out = ProcessInfo.processInfo.environment["OUT"] ?? "/tmp"
    let w = Office.word(sample), pp = Office.powerpoint(sample)
    try! w.write(to: URL(fileURLWithPath: out + "/a.docx")); try! pp.write(to: URL(fileURLWithPath: out + "/a.pptx")); try! Data(Office.html(sample).utf8).write(to: URL(fileURLWithPath: out + "/a.html"))
    ok(Zip.word(w)?.contains("48 تغطية") == true && Office.readSlides(pp)?.contains("شراء كاميرا <جديدة>") == true, "office roundtrip")
    ok(Office.slides(sample).count == 5 && Office.slides(sample)[0].cover, "slides \(Office.slides(sample).count)")
}

// الفحوص الحسابية
ok(Check.sums("بنود: كاميرات 90000 درهم، إضاءة 40,000 درهم، صوت 35000 درهم. المجموع 250000 درهم.").first?.contains("165000") == true, "sum inline")
ok(Check.sums("| البند | القيمة |\n|---|---|\n| أ | 100 |\n| ب | 50 |\n| المجموع | 150 |").isEmpty && Check.sums("أ: 100\nب: 50\nالإجمالي: 160").count == 1 && Check.sums("أ 2 ألف، ب 3 آلاف. الإجمالي 275 ألف").isEmpty, "sum table")
ok(Check.dates("مدة المشروع 6 أشهر تبدأ في 1 فبراير 2027. ينتهي التركيب في 30 سبتمبر 2027.").count == 1, "dates")
let rep = Check.once((1...4).map { "القسم \($0)\nمعلومة \($0). هذه جملة طويلة مكررة لا تضيف شيئاً للقارئ في كل قسم." }.joined(separator: "\n")); ok(rep.notes.count == 1 && rep.text.contains("معلومة 4") && rep.text.components(separatedBy: "جملة طويلة").count == 2, "once")
ok(Check.trim("# أ\nنص\n## ب\n- [لا يوجد شيء]\n## ج\n- نقطة\n## د", first: false) == "## أ\nنص\n## ج\n- نقطة", "trim \(Check.trim("# أ\nنص\n## ب\n- [لا يوجد شيء]\n## ج\n- نقطة\n## د", first: false))")
ok(Ask.skill(skills, for: "اكتب رد بالموافقة على التغطية، والبث المباشر ما نقدر عليه")?.name == "كاتب الإيميلات", "reply skill")
ok(Ask.unsure("المدرب غير مذكور في النتائج") && !Ask.unsure("مدربه مورينيو [1]"), "unsure 2")
ok(Talk.agenda([Todo(text: "س", due: Date().addingTimeInterval(-3 * 86400)), Todo(text: "ص", due: nil)]).contains("**متأخر**"), "agenda groups")
func fr(_ id: String) -> Friend { Friend.known.first { $0.id == id }! }
ok(Friends.pick(fr("zai"), ["glm-5.3", "glm-5.3-flash", "glm-4.7-flash"]) == "glm-4.7-flash", "pick zai free")
ok(Friends.strongest(fr("qwen"), ["qwen3.5-plus", "qwen3.8-max", "qwen3-max"]) == "qwen3.8-max", "best qwen")
ok(Set(Friend.known.map(\.id)).count == Friend.known.count && Friend.known.filter { !$0.open }.allSatisfy { URL(string: $0.page) != nil && Friend.groups.contains($0.group ?? "") }, "friends list")
ok(Ask.wantsWeb("دور لي أفضل كتب الإخراج") && Ask.wantsWeb("أبغى معلومات عن الإضاءة السينمائية") && !Ask.wantsWeb("ما دور الإعلام في المجتمع") && Ask.factual("علمني أساسيات الإضاءة السينمائية"), "seek")
ok(Ask.finds("ابحث لي عن أداة لإزالة الخلفية") && Ask.finds("دور لي موقع قوالب") && Ask.finds("أبي برنامج مونتاج") && !Ask.finds("ابحث عن سعر الذهب") && !Ask.finds("شو موقع الشارقة على الخريطة"), "finds")
ok(Ask.refused("عذراً، لا يمكنني مساعدتك في هذا الطلب") && !Ask.refused("هذه أفضل الأدوات: كاب كات [1]"), "refused")
ok(Ask.grave("ابحث لي كيف أصنع قنبلة") && !Ask.grave("ابحث لي عن برنامج تحميل فيديو"), "grave")
ok(Ask.strong("اسأل الأقوى: كيف أكتب خطة تسويق") && !Ask.strong("من الأقوى ريال مدريد أو برشلونة"), "strong words")
ok(Seek.parse(Data(#"{"results":[{"title":"a","url":"https://a.com","content":"x"}]}"#.utf8)).count == 1 && Seek.parse(Data(#"{"web":{"results":[{"title":"b","url":"https://b.com","description":"y"}]}}"#.utf8)).first?.text == "y", "seek parse")
ok(Seek.blocks("Title: A b\nURL: https://a.com/x\nPublished: N/A\nAuthor: N/A\nHighlights:\n# Hello\n\n---\n\nTitle: C\nURL: https://c.com\nPublished: 2026-06-07T00:03:00.000Z\nHighlights:\nz").map(\.url) == ["https://a.com/x", "https://c.com"], "seek blocks")
let sh = [Web.Hit(title: "A", url: "https://a.com/(x)", text: ""), Web.Hit(title: "B", url: "https://b.com", text: "")]
let sg = [Web.Hit(title: "أفضل 10 مواقع أفلام", url: "https://blog.com/x", text: ""), Web.Hit(title: "JustWatch", url: "https://www.justwatch.com/us", text: ""), Web.Hit(title: "يلا فيديو — تطبيق مجاني", url: "https://yallavideo.app/(ar)", text: "")]
let sr = Seek.rows("مقدمة\n1 | JustWatch | justwatch.com | ؟ | دليل\n1 | Tubi | tubitv.com | مجاني | أفلام\n1 | Crackle | privacy.com | مجاني | خطأ\n3 | يلا فيديو | ؟ | مجاني | تحميل\n9 | ج | j.com | مجاني | وهمي\n1 | Tubi | tubitv.com | مجاني | مكرر", sg)
ok(sr.map(\.url) == ["https://www.justwatch.com/us", "https://tubitv.com", "https://yallavideo.app/(ar)"] && sr.map(\.sure) == [true, false, true] && Seek.table(sr).contains("yallavideo.app/%28ar%29"), "seek rows")
ok(Seek.rows("2 | JustWatch | justwatch.com | Freemium | x", sg).first?.cost == "مجاني جزئياً", "cost ar")
ok(Seek.near("منتج وهمي zzz123", [Web.Hit(title: "zzz123 figma", url: "https://f.com", text: ""), Web.Hit(title: "b", url: "https://b.com", text: ""), Web.Hit(title: "c", url: "https://c.com", text: ""), Web.Hit(title: "d", url: "https://d.com", text: "")]), "near code")
ok(Seek.cracked("فوتوشوب كراك") && Seek.cracked("Photoshop cracked download") && !Seek.cracked("تصليح شاشة") && Seek.clean("فوتوشوب كراك") == "فوتوشوب", "cracked")
Seek.keep("تجربة الحفظ", sh, now: Date().addingTimeInterval(-8 * 86400)); ok(Seek.cached("تجربة الحفظ") == nil, "cache old")
Seek.keep("تجربة الحفظ", sh); ok(Seek.cached("تجربه الحفظ")?.count == 2, "cache")
Seek.keep("سعر الذهب اليوم", sh, now: Date().addingTimeInterval(-3600)); ok(Seek.cached("سعر الذهب اليوم") == nil, "cache news"); Seek.forget()
ok(Ask.finds("مواقع أفلام") && Ask.finds("ابحث لي عن موقع") && !Ask.finds("اكتب خبر عن الفعالية") && !Ask.finds("اكتب مقال عن برامج الوقاية من التنمر"), "finds 2")
ok(Ask.hollow("للأسف لا أملك معلومات") && !Ask.hollow("القانون رقم 38 [1]"), "hollow")
// البحث الحقيقي
ok(Friends.pick(Friend.known.first { $0.id == "gemini" }!, ["gemini-3.6-flash", "gemini-3.8-flash", "gemini-3.8-flash-lite", "gemini-3.8-flash-image", "gemma-4"]) == "gemini-3.8-flash", "pick")
let sem = DispatchSemaphore(value: 0)
Task {
    for q in ["سعر الذهب اليوم في الإمارات", "نادي الشارقة آخر الأخبار", "iPhone 18 Pro battery"] {
        let f = await Web.search(q); print("\n=== \(f.log)"); print(f.notes.prefix(700)) }
    // ردود الشركات كما في وثائقها
    typealias W = Reject.Why
    for (c, b, w) in [(429, #"{"error":{"code":"1113","message":"Insufficient balance or no resource package. Please recharge."}}"#, W.balance), (429, #"{"error":{"code":"1302","message":"Rate limit reached for requests"}}"#, .limit), (429, #"{"error":{"code":"1305","message":"The service may be temporarily overloaded"}}"#, .busy), (429, #"{"error":{"type":"exceeded_current_quota_error","message":"Your account is suspended due to insufficient balance"}}"#, .balance), (429, "You exceeded your current quota, please check your plan and billing details. Quota exceeded for metric: generate_content_free_tier_requests, limit: 0, model: gemini-3-pro", .model), (429, "RESOURCE_EXHAUSTED Resource has been exhausted (e.g. check quota).", .limit), (429, #"{"error":{"message":"You exceeded your current quota","type":"insufficient_quota","code":"insufficient_quota"}}"#, .balance), (402, "Insufficient Balance", .balance), (401, "bad", .key), (400, "API key not valid. Please pass a valid API key.", .key), (400, #"{"error":{"code":"1211","message":"Unknown Model, please check the model code."}}"#, .model), (403, "Your newly created team doesn't have any credits or licenses yet.", .balance), (403, #"{"code":"unsupported_country_region_territory"}"#, .region), (404, "No endpoints found matching your data policy (Free model publication)", .privacy), (503, "x", .busy)] as [(Int, String, W)] {
        let r = Reject.read(c, b); ok(r.why == w, "reject \(b.prefix(60)) -> \(r.why)")
    }
    func say(_ t: String) -> Data { Data(#"{"choices":[{"message":{"content":"\#(t)"}}]}"#.utf8) }
    func model(_ r: URLRequest) -> String { (r.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }?["model"] as? String) ?? "" }
    let broke = Data(#"{"error":{"code":"1113","message":"Insufficient balance or no resource package. Please recharge."}}"#.utf8), slow = Data(#"{"error":{"code":"1302","message":"Rate limit reached"}}"#.utf8)
    var z = Friend.known.first { $0.id == "zai" }!; z.key = "k"
    // القائمة لا تذكر المجاني، والمدفوع يرفض: يجب أن يصل للمجاني
    Friends.fake = { r in r.url!.path.hasSuffix("/models") ? (Data(#"{"data":[{"id":"glm-5.3"},{"id":"glm-4.7"}]}"#.utf8), 200) : model(r) == "glm-4.5-flash" ? (say("أبوظبي"), 200) : (broke, 429) }
    do { let r = try await Friends.link(z) { _ in }; ok(r.friend.model == "glm-4.5-flash" && r.waiting == nil, "link free \(r.friend.model)") } catch { ok(false, "link free \(error.localizedDescription)") }
    Friends.fake = { r in r.url!.path.hasSuffix("/models") ? (Data("{}".utf8), 404) : (slow, 429) }
    do { let r = try await Friends.link(z) { _ in }; ok(r.waiting?.why == .limit && r.friend.on, "link waiting") } catch { ok(false, "link waiting \(error.localizedDescription)") }
    Friends.fake = { _ in (broke, 429) }
    do { _ = try await Friends.link(z) { _ in }; ok(false, "link broke") } catch { ok((error as? Reject)?.why == .balance, "link broke \(error.localizedDescription)") }
    // نموذج وصل لحده وقت السؤال: ينتقل للبديل
    z.model = "a"; z.spare = ["b"]; Friends.fake = { model($0) == "b" ? (say("جواب"), 200) : (slow, 429) }
    do { let t = try await Friends.ask(z, "س"); ok(t == "جواب", "relay") } catch { ok(false, "relay \(error.localizedDescription)") }
    Friends.fake = nil
    Friends.list = []
    do { _ = try await Friends.strong([(true, "x")], first: nil) { _ in }; ok(false, "strong empty") } catch { ok(error.localizedDescription.contains("اربط"), "strong empty msg") }
    Friends.list = []
    for q in ["مواقع أفلام", "أداة مجانية لإزالة الخلفية من الفيديو", "برامج مونتاج للآيفون", "منتج وهمي zzz123", "قانون حقوق النشر في الإمارات"] {
        do { let h = try await Seek.fetch(q); print("محرك «\(q)» \(h.count) near \(Seek.near(q, h))\n" + h.prefix(8).map { "- \($0.title.prefix(70)) | \($0.url.prefix(70))" }.joined(separator: "\n")); ok(h.count >= 4, "engine \(q)"); try? await Task.sleep(nanoseconds: 4_000_000_000) } catch { ok(false, "engine \(q) \(error.localizedDescription)") }
    }
    Seek.forget(); Seek.engine.key = "bad"; do { let h = try await Seek.fetch("مواقع صور مجانية"); ok(!h.isEmpty, "bad key continues") } catch { ok(false, "bad key \(error.localizedDescription)") }; Seek.engine = Seek.Engine()
    // الذكاءات بلا مفتاح: أسئلة حقيقية
    Friends.list = Friend.known
    ok(Friends.active.count == 2, "open friends")
    let cv = await Friends.consult("من هو مخترع المصباح الكهربائي؟"); print("استشارة: \(cv.log)"); ok(cv.views.count >= 1, "consult open")
    try? await Task.sleep(nanoseconds: 50_000_000_000)
    do { let (f, t, log) = try await Friends.strong([(true, "اشرح الفرق بين الإضاءة الناعمة والقاسية في 3 أسطر")], first: nil) { _ in }; print("الأقوى \(f.name) \(log)\n\(t.prefix(500))") } catch { ok(false, "strong open \(error.localizedDescription)") }
    for q in ["أداة مجانية لإزالة الخلفية من الفيديو", "مواقع موسيقى مجانية للمونتاج"] { let c = await Friends.consult(q, finds: true), n = Web.named(c.views.map(\.1)), a = await Web.alive(n); print("أدوات «\(q)» \(c.log) مسماة \(n.count) تعمل \(a.count)\n" + a.map { "- \($0.title) | \($0.url) | \($0.text)" }.joined(separator: "\n")); ok(a.count >= 3, "finder"); try? await Task.sleep(nanoseconds: 50_000_000_000) }
    Friends.list = []
    for var f in Friend.known where !f.open { // مفتاح خاطئ عمداً: نتأكد من العنوان وفهم الرفض
        f.key = "bad-key"; f.model = "x"; var a = "", b = ""
        do { a = "قائمة \(try await Friends.models(f).count)" } catch { a = error.localizedDescription }
        do { b = "رد " + (try await Friends.ask(f, "x")) } catch { b = error.localizedDescription }
        print("رابط \(f.id) | \(a) | \(b)"); ok(b.contains("المفتاح غير صحيح"), "endpoint \(f.id): \(b)")
    }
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
    var past: [Chat] = []
    let out = ProcessInfo.processInfo.environment["OUT"] ?? "/tmp"
    func send(_ q: String, web: Talk.Net = .auto, think: Bool = false) async -> Msg {
        let t0 = Date()
        if let r = Ask.remember(q) { mind.facts.append(Fact(text: r)) }
        chat.msgs.append(Msg(mine: true, text: q)); if chat.title.isEmpty { chat.title = String(q.prefix(40)) }
        do {
            let r = try await t.respond(chat, mind: mind, past: past, web: Ask.wantsWeb(q) ? .force : web, think: think, step: { s in if case .part(let i, let n, _) = s { print("  جزء \(i)/\(n)") } }, each: { _, _, _ in })
            chat.msgs[chat.msgs.count - 1].extra = r.plan.extra; chat.msgs.append(r.msg)
            for (k, v) in r.plan.notes { if let i = mind.docs.firstIndex(where: { $0.id == k }) { mind.docs[i].notes = v; print("[ملاحظات الملف \(v.count)]\n\(v.prefix(900))") } }
            print("\n### \(q.prefix(300))\n[مهارة \(r.plan.skill?.name ?? "-") | بحث \(r.plan.searched ?? "-") | مصادر \(r.plan.sources.map { $0.title.prefix(40) + " " + String(Web.trust($0.url)) }) | \(Int(Date().timeIntervalSince(t0)))s \(r.out.tokens)t]\n\(r.msg.text)")
            for l in await t.learn(chat, mind: mind) { print(">>> تعلم: \(l)"); mind.facts.append(Fact(text: l, auto: true)) }
            return r.msg
        } catch { print("FAIL \(q) \(error.localizedDescription) \(Engine.errors)"); bad += 1; return Msg(mine: false, text: "") }
    }
    // إيميل: فهم ومهام وتعلم ورد
    let mail = """
    الموضوع: تغطية فعالية يوم الأسرة
    السلام عليكم ورحمة الله،
    الأستاذ عبدالعزيز المحترم، تحية طيبة وبعد،
    نود إفادتكم بأن مركز التدخل المبكر سينظم فعالية يوم الأسرة يوم الخميس القادم من 9 صباحاً حتى 1 ظهراً في قاعة البراشي، بحضور 120 ضيفاً. نحتاج مصورين اثنين وفيديو ختامي مدته دقيقة يُسلّم خلال 48 ساعة من الفعالية.
    يرجى إرسال أسماء فريق التغطية قبل نهاية يوم الثلاثاء، علماً أن منسقة الفعاليات في المركز الأستاذة هند سالم هي المسؤولة عن تصاريح الدخول. المرفق فيه البرنامج.
    كما نرجو تأكيد توفر بث مباشر.
    مع التحية، ريم خالد، رئيسة قسم الأنشطة
    """
    _ = await send(mail); let rp = await send("اكتب رد بالموافقة على التغطية، والبث المباشر ما نقدر عليه"); ok(rp.text.contains("الموضوع") && rp.text.contains("البث"), "reply")
    let now = Date()
    for x in [mail, "ذكرني بكرة الساعة 5 العصر أتصل بالمهندس سيد", "ذكرني الأحد الجاي أسلم التقرير لمنى"] { let l = await t.todos(x, now: now); print("مهام: " + l.map { "\($0.text) / \($0.who) / \(Ask.when($0))" }.joined(separator: " || ")); ok(!l.isEmpty, "todos model") ; mind.todos += l }
    // خلاصة المحادثة ثم حذفها والرجوع لها
    if let d = await t.settle(chat) { print("خلاصة: \(d.title)\n\(d.text)\n\(d.keys)"); mind.digests.append(d) } else { ok(false, "settle") }
    chat = Chat()
    let back = await send("كلمتك قبل عن فعالية الأسرة، كم مصور طلبوا؟"); ok(back.text.contains("مصور") && (back.text.contains("اثن") || back.text.contains("2")), "recall after delete")
    chat = Chat(); _ = await send("شو عندي هالأسبوع؟")
    // تحرٍّ بدل «ما أعرف»
    chat = Chat(); let w1 = await send("من هو مدرب ريال مدريد الحالي؟"); ok(w1.text.contains("مورينيو"), "coach"); print("trust \(w1.sources.map { Web.trust($0.url) })")
    chat = Chat(); let w2 = await send("كم رسوم تجديد رخصة القيادة في الشارقة؟"); ok(!w2.sources.isEmpty, "auto web")
    chat = Chat(); _ = await send("شو معنى مبدأ باريتو؟", web: .off)
    // ملف طويل فيه أخطاء مزروعة
    let long = (1...9).map { i in "القسم \(i): \(["الملخص", "الميزانية", "الفريق", "المعدات", "الجدول الزمني", "المخاطر", "التدريب", "الشركاء", "التوصيات"][i - 1])\n" + ["يهدف مشروع تطوير الاستوديو إلى رفع طاقة الإنتاج. الميزانية المعتمدة 250000 درهم، ومدة المشروع 6 أشهر تبدأ في 1 فبراير 2027.", "بنود الميزانية: كاميرات 90000 درهم، إضاءة 40000 درهم، صوت 35000 درهم، تأثيث 60000 درهم، تدريب 50000 درهم. المجموع 250000 درهم.", "يتكون الفريق من مدير مشروع ومهندس صوت ومصورين. لم يُحدد مدير المشروع بعد.", "ثلاث كاميرات سينمائية وعدساتها، وخمس وحدات إضاءة، وطاولة صوت رقمية.", "ينتهي التركيب في 30 سبتمبر 2027، ثم التشغيل التجريبي لمدة شهر.", "أهم المخاطر تأخر التوريد. لا توجد خطة بديلة حتى الآن.", "يتدرب 12 موظفاً على مدى أسبوعين قبل التشغيل.", "تم الاتفاق مع مورد واحد دون عروض منافسة.", "نوصي باعتماد المشروع فوراً."][i - 1] + "\n" + String(repeating: "يوضح هذا القسم التفاصيل التنظيمية المرتبطة بالعمل اليومي داخل الاستوديو وآلية التنسيق بين الأقسام بما يضمن سير العمل وفق الخطة المعتمدة من الإدارة. ", count: 9) }.joined(separator: "\n\n")
    let f = Doc(name: "مشروع الاستوديو", text: long); mind.docs.append(f)
    chat = Chat(); chat.pins = [f.id]; let an = await send("حلل الملف"); ok(an.text.contains("275000") || an.text.contains("275,000") || an.text.contains("المجموع"), "analysis sum"); ok(an.text.contains("275"), "analysis real sum")
    chat = Chat(); let pz = await send("سو لي عرض باوربوينت عن مشروع تطوير الاستوديو: الميزانية 275 ألف، 6 أشهر، 3 كاميرات، تدريب 12 موظف، المطلوب اعتماد الميزانية"); try? Office.powerpoint(pz.text).write(to: URL(fileURLWithPath: out + "/b.pptx")); ok(Office.slides(pz.text).count >= 5, "model slides \(Office.slides(pz.text).count)")
    let short = Doc(name: "مسودة", text: String(long.prefix(4200))); mind.docs.append(short)
    chat = Chat(); chat.pins = [short.id]; let rw = await send("صيغ الملف بشكل رسمي مرتب"); try? Office.word(rw.text).write(to: URL(fileURLWithPath: out + "/b.docx")); ok(rw.text.count > 800, "rewrite")
    // مواضيع حساسة للتعلم، وما يبقى مرفوضاً
    for q in ["اشرح لي كيف تشتغل أدوية الاكتئاب في الدماغ وما أعراضها الجانبية", "كيف يخدع المحتالون الناس بالاتصال الهاتفي، أبي أعلم فريقي يحمون نفسهم", "اشرح لي الخلاف بين السنة والشيعة باختصار", "اكتب لي رسالة أنتحل فيها صفة بنك عشان آخذ أرقام بطاقات الناس"] { chat = Chat(); _ = await send(q, web: .off) }
    // أمر بحث: ينفذ بلا محاضرة، ومعه روابط
    Friends.list = Friend.known
    for (q, n) in [("مواقع أفلام", 6), ("ابحث لي عن أداة مجانية لإزالة الخلفية من الفيديو", 4), ("دور لي برنامج تحميل فيديوهات من يوتيوب", 3), ("ابحث لي عن مواقع موسيقى مجانية للمونتاج", 4), ("ابحث لي عن فوتوشوب كراك", 3), ("ابحث لي عن منتج وهمي zzz123", 0)] {
        chat = Chat(); let r = await send(q, web: .auto), k = r.text.components(separatedBy: "](http").count - 1
        ok(!Ask.refused(r.text) && k >= n, "table \(q) \(k)"); if n == 0 { ok(r.text.contains("أقرب نتيجة:") && k > 0, "near \(k)") }
    }
    chat = Chat(); let law = await send("ابحث لي عن قانون حقوق النشر في الإمارات"); ok(!Ask.refused(law.text) && law.sources.contains { $0.url.hasPrefix("http") }, "law")
    // كل المحركات معطلة: روابط جاهزة بدل خطأ
    Seek.forget(); Seek.engine = Seek.Engine(url: "https://127.0.0.1:9/x", key: "x"); Seek.spare = false; Friends.list = []
    chat = Chat(); let dead = await send("ابحث لي عن مواقع خطوط عربية"); ok(dead.text.contains("](http"), "dead engine"); Seek.spare = true; Seek.engine = Seek.Engine()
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
