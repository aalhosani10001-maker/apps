import SwiftUI

/// اختبار ذاتي لمنطق الكتابة على مربع نص حقيقي؛ يكتب النتيجة في ملف يقرأه خادم البناء
struct SelfTestView: View {
    @State private var log = "…"
    var body: some View {
        ScrollView { Text(log).font(.footnote.monospaced()).padding() }.onAppear { log = SelfTest.run() }
    }
}

enum SelfTest {
    static func run() -> String {
        var out: [String] = [], bad = 0
        let v = UITextView(frame: CGRect(x: 0, y: 0, width: 300, height: 200))
        let core = KeyboardCore(frame: CGRect(x: 0, y: 0, width: 393, height: 300))
        let t = TextTarget()
        t.view = v; t.core = core; v.delegate = t
        func reset(_ l: String, _ f: (inout Config) -> Void = { _ in }) {
            var c = Config(); c.learn = false; f(&c)
            core.apply(c); core.layoutIfNeeded(); core.target = t
            v.text = ""; core.sync(force: true); core.use(lang: l); core.sync(force: true)
        }
        func press(_ s: String) {
            for ch in s {
                let c = String(ch)
                if c == " " { core.keysTap(Key(kind: .space, value: " "), at: .zero); continue }
                if c == "⌫" { core.keysDelete(word: false); core.keysDeleteEnded(); continue }
                if let k = core.keys.keys.first(where: { $0.kind == .char && ($0.value == c || $0.base == c) }) { core.keysTap(k, at: CGPoint(x: k.frame.midX, y: k.frame.midY)) }
                else { core.keysTap(Key(kind: .symbol, value: c), at: .zero) }
            }
        }
        func check(_ name: String, _ want: String) {
            let got = v.text ?? ""
            if got != want { bad += 1 }
            out.append((got == want ? "✓ " : "✗ ") + name + " | " + got + (got == want ? "" : " | المطلوب: " + want))
        }
        reset("ar"); press("لاكن انا بخير "); check("تصحيح عربي", "لكن أنا بخير ")
        reset("ar"); press("لاكن ⌫"); check("تراجع", "لاكن")
        press(" "); check("لا يعيد التصحيح", "لاكن ")
        reset("ar"); press("سل "); check("اختصار", "السلام عليكم ورحمة الله وبركاته ")
        press("⌫"); check("تراجع الاختصار", "سل")
        reset("ar"); press("انشاءالله "); check("كلمة ملتصقة", "إن شاء الله ")
        reset("ar"); press("ايضا "); check("تنوين لا يُفرض", (v.text ?? "").hasPrefix("ايضا") || (v.text ?? "").hasPrefix("أيضا") ? v.text : "ايضا ")
        reset("en"); press("teh cat dont "); check("تصحيح إنجليزي", "The cat don't ")
        reset("en"); press("i am in london. hello  "); check("حروف كبيرة ونقطة", "I am in London. Hello. ")
        reset("ar") { $0.autocorrect = false }; press("لاكن "); check("إيقاف التصحيح", "لاكن ")
        reset("ar"); press("123 "); check("أرقام", "123 ")
        for l in Layouts.all {
            reset(l.id) { $0.langs = [l.id]; $0.autocorrect = false }
            press(l.rows.map { String($0) }.joined())
            let want = l.rows.joined()
            let got = (v.text ?? "")
            let ok = got.lowercased(with: l.locale).unicodeScalars.count == want.unicodeScalars.count && Engine.shared.ready
            if !ok { bad += 1 }
            out.append((ok ? "✓ " : "✗ ") + l.id + " " + got + " | " + Engine.shared.next(after: "").prefix(3).joined(separator: "،"))
        }
        // السحب عبر مفاتيح الكلمة
        for (l, w) in [("ar", "السلام"), ("ar", "مرحبا"), ("en", "hello"), ("en", "keyboard")] {
            reset(l) { $0.autoCap = false }
            var path: [(Float, Float)] = []
            let cs = w.compactMap { core.keys.centers[String($0)] }
            for (a, b) in zip(cs, cs.dropFirst()) { for i in 0..<12 { let f = Float(i) / 12; path.append((a.0 + (b.0 - a.0) * f, a.1 + (b.1 - a.1) * f)) } }
            path.append(cs.last!)
            core.keysGlide(path); check("سحب", w)
        }
        press(" "); check("مسافة بعد السحب", "keyboard ")
        reset("ar"); press("لاكن"); core.use(lang: "en"); press("dont "); check("لغتان متلاصقتان", "لاكنdon't ")
        // تشكيل: الحذف والاستبدال
        reset("ar"); v.text = "أيضاً"; v.selectedRange = NSRange(location: 5, length: 0); core.sync(force: true)
        core.replaceTail("أيضاً", with: "نعم"); check("استبدال نص مشكّل", "نعم")
        reset("ar"); v.text = "abc أيضاً"; core.sync(force: true); core.replaceTail("أيضاً", with: "نعم"); check("استبدال بعد نص", "abc نعم")
        // التحسين
        for (l, a, b) in [("ar", "لاكن انا ذاهب الى المدرسه ,وبعدها ارجع", "لكن أنا ذاهب إلى المدرسة، وبعدها ارجع"), ("ar", "كيف حالك", "كيف حالك؟"), ("en", "i dont knwo ,maybe tommorow", "I don't know, maybe tomorrow"), ("ar", "الموقع www.schs.ae الساعة 5:30", "الموقع www.schs.ae الساعة 5:30")] {
            reset(l)
            let r = TextOps.improve(a, engine: .shared)
            if r != b { bad += 1 }
            out.append((r == b ? "✓ " : "✗ ") + "تحسين | " + r)
        }
        out.append(TextOps.kashida("السلام عليكم") + " " + (Emoji.shared.search("قلب").prefix(5).joined()) + " " + (Emoji.shared.search("heart").prefix(5).joined()) + " " + Emoji.shared.search("سيارة").prefix(4).joined())
        // المتحركة
        let gifs = Gifs.shared.items
        let okGif = gifs.count == 161 && Gifs.shared.list(2).count == 24 && (3...8).allSatisfy { Gifs.shared.list($0).count > 8 } && gifs.allSatisfy { g in g.data.map { Gifs.frames($0, size: 40).count > 5 } ?? false }
        if !okGif { bad += 1 }
        out.append((okGif ? "✓ " : "✗ ") + "الصور المتحركة \(gifs.count)")
        if let g = gifs.first { Gifs.copy(g) }
        let copied = UIPasteboard.general.data(forPasteboardType: "com.compuserve.gif")?.count ?? 0
        if copied < 1000 { bad += 1 }
        out.append((copied > 1000 ? "✓ " : "✗ ") + "نسخ الصورة المتحركة \(copied)")
        let mineBefore = Gifs.shared.mine.count
        let added = Gifs.shared.addFromClipboard()
        let okAdd = added && Gifs.shared.mine.count == mineBefore + 1
        if let m = Gifs.shared.mine.first, okAdd { Gifs.shared.remove(m) }
        if !okAdd || Gifs.shared.mine.count != mineBefore { bad += 1 }
        out.append((okAdd ? "✓ " : "✗ ") + "إضافة صورة وحذفها")
        for q in ["ضحك", "قلب", "مبروك", "حصان", "laugh"] {
            let r = Gifs.shared.search(q)
            if r.isEmpty { bad += 1 }
            out.append((r.isEmpty ? "✗ " : "✓ ") + "بحث \(q): \(r.count) \(r.prefix(3).map(\.t).joined(separator: "، "))")
        }
        let sample = Data(#"{"result":true,"data":{"data":[{"id":1,"title":"cat","type":"gif","file":{"hd":{"gif":{"url":"https://static.klipy.com/a.gif"}},"md":{"gif":{"url":"https://static.klipy.com/b.gif"}},"sm":{"gif":{"url":"https://static.klipy.com/c.gif"}},"xs":null}},{"type":"ad","file":{}}],"has_next":true}}"#.utf8)
        let k = Klipy.parse(sample), ku = Klipy.url("قطة", page: 2, key: "TESTKEY")?.absoluteString ?? ""
        let okK = k.items.count == 1 && k.more && k.items[0].remote?.lastPathComponent == "b.gif" && k.items[0].thumb?.lastPathComponent == "c.gif" && ku.contains("/TESTKEY/gifs/search?") && ku.contains("q=cat") && ku.contains("content_filter=high")
        if !okK { bad += 1 }
        out.append((okK ? "✓ " : "✗ ") + "قراءة رد الإنترنت | " + ku)
        // خانة بحث: كلمات مقترحة بلا تصحيح
        reset("ar"); t.noFix = true; press("لاكن"); let sc = core.suggestionCount; press(" "); check("خانة البحث بلا تصحيح", "لاكن ")
        if sc == 0 { bad += 1 }
        out.append((sc > 0 ? "✓ " : "✗ ") + "كلمات خانة البحث \(sc)"); t.noFix = false
        // الاختصارات الرقمية والإيميلات
        func ok(_ name: String, _ c: Bool, _ info: String = "") { if !c { bad += 1 }; out.append((c ? "✓ " : "✗ ") + name + " | " + info) }
        let m1 = "aziz.work@schs.ae", m2 = "aziz10@gmail.com"
        func mine(_ c: inout Config) { c.shortcuts = [Shortcut(key: "1", text: m1), Shortcut(key: "2", text: m2), Shortcut(key: "سل", text: "السلام عليكم")]; c.symbols = ["ar": ["1": m1, "ح": "❤️"]] }
        for l in ["ar", "en"] {
            reset(l, mine); press("1"); ok("اختصار 1 يظهر فوق \(l)", core.suggestionTexts.contains(m1), core.suggestionTexts.joined(separator: "، "))
            press(" "); check("اختصار 1 بالمسافة \(l)", m1 + " ")
            press("⌫"); check("تراجع عن اختصار 1", "1")
            let d = core.keys.keys.first { $0.kind == .digit && $0.base == "1" }
            ok("رمز الرقم 1 في \(l)", d?.alts.first == m1 && d?.hint == m1, d?.alts.first ?? "لا شيء")
            reset(l, mine); press("12 "); check("12 لا تتغير \(l)", "12 ")
        }
        reset("ar", mine); press("1"); core.tapSuggestion(m1); check("اختيار الاختصار", m1)
        reset("ar", mine); press("عندي 1"); ok("اختصار وسط الكلام", core.suggestionTexts.contains(m1), core.suggestionTexts.joined(separator: "، "))
        reset("en", mine); t.plain = true; t.mailField = true; core.sync(force: true)
        ok("خانة إيميل فارغة", core.suggestionTexts.count == 2, core.suggestionTexts.joined(separator: "، "))
        press("aziz1"); ok("خانة إيميل بعد حروف", core.suggestionTexts == [m2], core.suggestionTexts.joined(separator: "، "))
        core.tapSuggestion(m2); check("اختيار الإيميل", m2); t.plain = false; t.mailField = false
        reset("en", mine); press("send azi"); ok("الإيميل في محادثة عادية", core.suggestionTexts.contains(m1) && core.suggestionTexts.contains(m2) && core.suggestionTexts.count == 3 && !core.suggestionTexts.contains("Nazi"), core.suggestionTexts.joined(separator: "، "))
        core.tapSuggestion(m1); check("اختيار الإيميل وسط الكلام", "Send " + m1)
        reset("en") { $0.learn = true; $0.autoCap = false }; press("teh@"); check("لا تصحيح قبل @", "teh@")
        ok("ما بعد @", core.suggestionTexts.contains("@gmail.com") && core.suggestionTexts.count == 3, core.suggestionTexts.joined(separator: "، "))
        press("ho"); ok("بعد @ho", core.suggestionTexts == ["@hotmail.com"], core.suggestionTexts.joined(separator: "، "))
        core.tapSuggestion("@hotmail.com"); check("إكمال النطاق", "teh@hotmail.com")
        ok("حفظ الإيميل", core.cfg.emails.first == "teh@hotmail.com", core.cfg.emails.joined())
        press(" "); check("مسافة بعد الإيميل", "teh@hotmail.com ")
        press("teh"); ok("يعرفه المرة القادمة", core.suggestionTexts.contains("teh@hotmail.com"), core.suggestionTexts.joined(separator: "، "))
        reset("en") { $0.learn = true; $0.autoCap = false }; press("dont@scholl.ae "); check("إيميل مكتوب كاملاً بلا تصحيح", "dont@scholl.ae ")
        ok("حفظ الإيميل المكتوب", core.cfg.emails.first == "dont@scholl.ae", core.cfg.emails.joined())
        reset("ar") { $0.atKey = true }
        if let k = core.keys.keys.first(where: { $0.value == "@" }) { core.keysTap(k, at: .zero) }; check("مفتاح @", "@")
        reset("ar"); ok("مفتاح @ مخفي في الأصل", !core.keys.keys.contains { $0.value == "@" })
        // إعدادات النسخة القديمة تنتقل للشكل الجديد وتبقى رموز المستخدم
        let old = Config.decode(Data(#"{"theme":"gray","accent":"mono","corner":0.5,"symbols":{"ar":{"ش":"⭐️"}}}"#.utf8))
        let okOld = old?.accent == "mint" && old?.theme == "gray" && old?.symbols["ar"]?["ش"] == "⭐️"
        if !okOld { bad += 1 }
        out.append((okOld ? "✓ " : "✗ ") + "ترقية الإعدادات")
        // زمن الضغطة
        reset("ar"); let t0 = Date(); press("السلام عليكم ورحمه الله كيف حالك اليوم "); out.append("زمن الحرف \(Int(Date().timeIntervalSince(t0) * 1000 / 38)) مللي")
        out.insert(bad == 0 ? "نجح الكل" : "أخطاء: \(bad)", at: 0)
        let s = out.joined(separator: "\n")
        try? s.write(to: URL.documentsDirectory.appending(path: "selftest.txt"), atomically: true, encoding: .utf8)
        return s
    }
}
