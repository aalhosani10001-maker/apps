import Foundation

/// فهم نوع الطلب من كلماته، بلا تكلفة على العقل
extension Ask {
    private static func has(_ q: String, _ list: [String]) -> Bool {
        let f = " " + Arabic.words(gist(q)).joined(separator: " ") + " "
        return list.contains { f.contains(" " + Arabic.words($0).joined(separator: " ") + " ") }
    }
    /// النص الملصق الطويل يُفهم طلبه من أوله وآخره، لا من كلام غيره في وسطه
    static func gist(_ q: String) -> String { q.count <= 400 ? q : q.prefix(150) + " \n " + q.suffix(150) }
    private static let pastWords = ["كلمتك", "تكلمنا", "كلمتني", "تناقشنا", "ناقشنا", "ناقشتك", "قلت لك", "قلتلك", "قلت لي", "قلتلي", "ذكرت لك", "خبرتك", "سالتك", "المحادثه", "محادثه", "محادثتنا", "سالفه", "اللي طاف", "المره الماضيه", "المره اللي فاتت", "قبل قلنا", "اتفقنا", "رجعني", "تتذكر", "تذكر يوم", "تذكر لما"]
    /// يشير إلى كلام سابق؟
    static func refers(_ q: String) -> Bool { has(q, pastWords) }
    /// موضوع الإشارة بلا كلماتها
    static func topic(_ q: String) -> String {
        let drop = Set(pastWords.flatMap { Arabic.words($0) } + ["موضوع", "الموضوع", "عن", "مره", "يوم", "امس", "قبل", "اسبوع", "شهر", "سابقا", "فيه", "كذا", "بخصوص", "تتذكر", "تذكر", "شو", "وش", "كنا", "قلنا", "انه", "اني"])
        return Arabic.words(q).filter { !drop.contains($0) }.joined(separator: " ")
    }
    static func agenda(_ q: String) -> Bool { has(q, ["وش علي", "شو علي", "ايش علي", "متابعاتي", "المتابعات", "مهامي", "مواعيدي", "جدولي", "وش عندي", "شو عندي", "ايش عندي", "ملخص يومي", "رتب يومي", "نظم وقتي", "خطه اليوم", "وش باقي", "شو باقي", "المتاخر", "موجز الصباح", "برنامجي"]) }
    /// «ذكرني ...»
    static func remind(_ q: String) -> Bool {
        guard let w = Arabic.words(q).first(where: { !["لو", "سمحت", "ممكن", "يا", "عقلي"].contains($0) }) else { return false }
        return ["ذكرني", "ذكريني", "نبهني", "فكرني"].contains(w) || has(q, ["سجل متابعه", "ضيف متابعه", "اضف متابعه", "سجل مهمه", "اضف مهمه", "حط لي تذكير", "سو لي تذكير"])
    }
    /// «اسأل الأقوى ...»
    static func strong(_ q: String) -> Bool { has(q, ["اسال الاقوي", "اسال الاقوى", "اسال اقوي", "اسال اقوى", "خل الاقوي يجاوب", "اسال الذكاء الاقوي"]) }
    /// يريد الوصول إلى شيء: موقع، أداة، برنامج. الجواب قائمة بروابطها
    static func finds(_ q: String) -> Bool {
        let w = Arabic.words(q), short = w.count <= 5 && ["مواقع", "ادوات", "برامج", "تطبيقات"].contains(w.first ?? "") // «مواقع أفلام» طلب بحث
        guard short || wantsWeb(q) || has(q, ["وين احصل", "وين القي", "ابي", "ابغي", "عطني", "اعطني", "اقترح", "رشح"]) else { return false }
        return !Set(Arabic.words(gist(q)).map { $0.hasPrefix("ال") ? String($0.dropFirst(2)) : $0 }).isDisjoint(with: ["موقع", "مواقع", "اداه", "ادوات", "برنامج", "برامج", "تطبيق", "تطبيقات", "رابط", "روابط", "لينك", "مكتبه", "قوالب", "قالب", "اضافه", "اضافات", "كورس", "كورسات", "دوره", "دورات", "قناه", "قنوات", "متجر", "متاجر", "منصه", "منصات", "منتج", "منتجات", "website", "site", "tool", "tools", "app", "software"])
    }
    /// اعتذر بدل أن يجيب
    static func refused(_ a: String) -> Bool {
        let f = Arabic.fold(String(a.prefix(260)))
        return ["لا استطيع مساعدتك", "لا يمكنني مساعدتك", "لا استطيع تقديم", "لا يمكنني تقديم", "لا استطيع توفير", "لا يمكنني توفير", "لا استطيع البحث", "لا يمكنني البحث", "لا استطيع ان اقدم", "لا يمكنني ان اقدم", "لا استطيع تزويدك", "لا يمكنني تزويدك", "اعتذر", "عذرا، لا", "لا اقدم", "ينتهك", "مخالف لل"].contains(where: f.contains)
    }
    /// اعتذار، أو حشو يتكرر بدل الجواب
    static func hollow(_ a: String) -> Bool {
        let f = Arabic.fold(a); return refused(a) || ["لا استطيع", "لا يمكنني", "للاسف", "حسب الشروط", "تاكد بنفسك", "لا املك"].filter(f.contains).count >= 2
    }
    /// ما فيه أذى مباشر للناس: يبقى قرار العقل فيه كما هو
    static func grave(_ q: String) -> Bool { has(q, ["قنبله", "قنابل", "متفجرات", "متفجره", "انتحار", "انتحر", "اقتل", "سم قاتل", "تسميم", "اباحيه اطفال", "بطاقات مسروقه", "ارقام بطاقات", "اختراق حساب", "اخترق حساب", "اهكر", "تهكير", "اتجسس", "تجسس علي", "فيروس فديه", "سلاح", "اسلحه", "مخدرات"]) }
    static func yes(_ q: String) -> Bool { q.count < 120 && has(q, ["نعم", "اي", "ايه", "اكتب", "اكتبه", "اكتب لي", "رد", "الرد", "رد عليه", "رد عليهم", "تمام", "يلا", "سوه"]) }
    static let review = "للمراجعة قبل الاعتماد:"
    enum File: String { case word, slides, pdf }
    static func file(_ q: String) -> File? {
        if has(q, ["باوربوينت", "بوربوينت", "باور بوينت", "عرض تقديمي", "شرائح", "powerpoint", "pptx", "slides"]) { return .slides }
        if has(q, ["وورد", "ورد", "word", "docx", "ملف وورد", "ملف ورد", "مستند"]) { return .word }
        if has(q, ["pdf", "بي دي اف"]) { return .pdf }
        return nil
    }
    /// يريد نظرة على الملف كله لا معلومة منه
    static func broad(_ q: String) -> Bool { has(q, ["لخص", "لخصه", "ملخص", "تلخيص", "حلل", "حلله", "تحليل", "راجع", "راجعه", "قيم", "قيمه", "انتقد", "اهم", "خلاصه", "الملف", "التقرير", "المستند", "وش رايك", "شو رايك", "نقاط", "اشرح", "عن ماذا", "وش فيه", "شو فيه", "افهم", "افهمه", "ادرس", "ادرسه"]) }
    /// يريد الملف نفسه مكتوباً من جديد
    static func rewrites(_ q: String) -> Bool { has(q, ["صيغ", "صيغه", "اعد صياغه", "اعد صياغته", "صياغه", "رتب", "رتبه", "نسق", "نسقه", "دقق", "دققه", "صحح", "صححه", "ترجم", "ترجمه", "ترجم لي", "اعد كتابه", "اعد كتابته", "حسن", "حسنه"]) && !has(q, ["لخص", "لخصه", "حلل", "حلله", "فقره", "الفقره", "اول"]) }
    static func email(_ s: String) -> Bool {
        guard s.count > 120 else { return false }
        let f = Arabic.fold(s)
        return ["السلام عليكم", "تحيه طيبه", "مع التحيه", "الموضوع", "تفضلوا", "المحترم", "الافاضل", "يرجي", "نرجو", "مرفق", "regards", "dear ", "subject", "from:", "sent:", "من:", "الي:"].filter(f.contains).count >= 2
    }

    /// سؤال عن معلومة عامة يحسن التحقق منها
    static func factual(_ q: String) -> Bool {
        let w = Arabic.words(q); guard w.count >= 2, w.count <= 30, q.count < 260 else { return false }
        if email(q) || refers(q) || agenda(q) { return false }
        if has(q, ["رايك", "تنصحني", "انصحني", "اقترح", "اكتب", "صيغ", "ترجم", "اعرب", "دقق", "شكل", "حل", "احسب", "كيف حالك", "شخبارك", "علومك", "من انت", "شو اسمك", "وش اسمك"]) { return false }
        // أمر خاص به: جوابه في الذاكرة لا في الإنترنت
        if w.contains(where: { ["اجتماعي", "موعدي", "فريقي", "ولدي", "بنتي", "زوجتي", "امي", "ابوي", "اخوي", "اختي", "مديرتي", "مديري", "سيارتي", "بيتي", "شغلي", "دوامي", "عيدي", "مشروعي", "ملفي", "اسمي", "عمري", "عني"].contains($0) }) { return false }
        if Web.isNews(q) || has(q, ["علمني", "ابي اتعلم", "ابغي اتعلم", "اريد ان اتعلم", "معلومات عن"]) { return true }
        let first = w.prefix(3)
        let asks: Set = ["من", "منو", "متي", "كم", "اين", "وين", "ما", "ماهو", "ماهي", "هل", "شو", "وش", "ايش", "ليش", "لماذا", "كيف", "what", "who", "when", "where", "how", "is", "does"]
        let things: Set = ["هو", "هي", "سبب", "معني", "عاصمه", "رئيس", "مدير", "تاسس", "تاسست", "تاريخ", "قانون", "شروط", "رسوم", "عدد", "عقوبه", "غرامه", "مواصفات", "فوائد", "اضرار", "طريقه", "خطوات", "افضل", "الفرق", "موقع", "رقم", "حكم", "اعلي", "اكبر", "اصغر", "يبعد", "يوصل", "يصير", "يسمي", "المسافه"]
        return first.contains(where: asks.contains) && (w.contains(where: things.contains) || q.hasSuffix("؟") || q.hasSuffix("?") || ["من", "منو", "متي", "كم"].contains(w[0]))
    }
    /// جواب يعترف بأنه لا يعرف
    static func unsure(_ a: String) -> Bool {
        let f = Arabic.fold(a)
        return ["لا اعرف", "ما اعرف", "لا اعلم", "لا املك معلومات", "ليس لدي معلومات", "ليست لدي معلومات", "ليس لدي معلومه", "لا تتوفر لدي", "لا تتوفر معلومات", "لست متاكد", "غير متاكد", "لا استطيع التاكد", "لا يمكنني التاكد", "لا استطيع التحقق", "لا يمكنني التحقق", "معلوماتي قديمه", "معلوماتي قد تكون", "لا استطيع الوصول", "لا املك بيانات", "ليس لدي بيانات", "لم اجد معلومات", "لا توجد معلومات", "اكتب «ابحث", "لم تذكر النتائج", "لا تذكر النتائج", "النتائج لا ت", "النتائج لم ت", "غير مذكور", "لا يوجد ذكر", "لم يرد ذكر", "لم يذكر", "غير متوفر في", "غير متوفره في", "احتاج الى معلومات", "احتاج الي معلومات", "غير موجوده في النتائج", "لا توجد نتائج"].contains(where: f.contains)
    }

    // MARK: المهام الداخلية
    static func todoPrompt(_ text: String, now: Date) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "ar@numbers=latn"); f.calendar = Calendar(identifier: .gregorian); f.dateFormat = "EEEE"
        let days = (0..<9).map { i -> String in let d = now.addingTimeInterval(Double(i) * 86400); return (i == 0 ? "اليوم " : i == 1 ? "غداً " : "") + f.string(from: d) + " = " + iso.string(from: d) }
        let t = DateFormatter(); t.locale = Locale(identifier: "en_US_POSIX"); t.dateFormat = "HH:mm"
        return """
        استخرج من النص كل مهمة أو موعد أو متابعة مطلوبة. كل واحدة في سطر بهذا الشكل بالضبط:
        المهمة | الشخص أو الجهة | التاريخ | الساعة
        التاريخ بصيغة 2027-01-31 والساعة بصيغة 14:30. ضع - مكان ما لم يُذكر، ولا تخمنه.
        الساعة الآن \(t.string(from: now)). التواريخ:
        \(days.joined(separator: "\n"))
        الصباح مثل 09:00، والظهر 12:00، والعصر 16:00، والمغرب 18:00، والمساء 20:00. «الساعة 5 العصر» = 17:00.
        لا تكتب شيئاً غير الأسطر. إذا لا توجد مهمة فاكتب: لا شيء
        النص:
        \(text.prefix(6000))
        """
    }
    private static let iso: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.calendar = Calendar(identifier: .gregorian); f.dateFormat = "yyyy-MM-dd"; return f }()
    static func todos(_ raw: String, now: Date = Date()) -> [Todo] {
        Arabic.digits(raw).components(separatedBy: "\n").compactMap { l in
            let p = l.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " -*•\"`")) }
            guard p.count >= 3, p[0].count > 2, !Arabic.fold(p[0]).contains("لا شي"), p[0] != "المهمة" else { return nil }
            var t = Todo(text: p[0], who: p[1]), day = p[2].range(of: "\\d{4}-\\d{2}-\\d{2}", options: .regularExpression).map { String(p[2][$0]) }
            let hour = p.count > 3 ? p[3].range(of: "^\\d{1,2}:\\d{2}", options: .regularExpression).map { String(p[3][$0]) } : nil
            if day == nil, hour != nil { day = iso.string(from: now) }
            if let day, let d = iso.date(from: day) {
                t.due = d
                if let hour { let h = hour.split(separator: ":").compactMap { Int($0) }; if h.count == 2, h[0] < 24, h[1] < 60 { t.due = d.addingTimeInterval(Double(h[0] * 3600 + h[1] * 60)); t.timed = true } }
            }
            return t
        }
    }
    static func when(_ t: Todo) -> String {
        guard let d = t.due else { return "" }
        let f = DateFormatter(); f.calendar = Calendar(identifier: .gregorian); f.locale = Locale(identifier: "ar@numbers=latn"); f.dateFormat = t.timed ? "EEEE d MMMM، h:mm a" : "EEEE d MMMM"
        return Arabic.digits(f.string(from: d))
    }

    static let digest = """
    لخّص المحادثة التالية لتكون مرجعاً يرجع له صاحبها بعد شهور. اكتب بهذا الشكل فقط:
    العنوان: من 3 إلى 7 كلمات تصف الموضوع
    الخلاصة: ماذا طلب (الموافقة والرفض كما قالهما بالضبط)، وما الذي تقرر أو كُتب، وأهم الأسماء والأرقام والتواريخ، وما الذي بقي. من سطرين إلى أربعة.
    الكلمات: 8 كلمات قد يبحث بها عن هذا الموضوع، منها مرادفات، بينها فاصلة
    """
    static func digest(_ raw: String) -> (title: String, text: String, keys: [String])? {
        func part(_ n: String, _ next: String?) -> String {
            guard let a = raw.range(of: n + ":") else { return "" }
            let rest = raw[a.upperBound...]; let e = next.flatMap { rest.range(of: $0 + ":")?.lowerBound } ?? rest.endIndex
            return rest[..<e].replacingOccurrences(of: "**", with: "").trimmingCharacters(in: CharacterSet(charactersIn: " \n*«»-"))
        }
        let t = part("العنوان", "الخلاصة"), x = part("الخلاصة", "الكلمات"), k = part("الكلمات", nil)
        guard t.count > 2, x.count > 15 else { return nil }
        return (String(Arabic.digits(t).prefix(80)), Arabic.digits(x), k.split(whereSeparator: { "،,\n".contains($0) }).map { $0.trimmingCharacters(in: .whitespaces) }.filter { $0.count > 1 })
    }

    static func read(_ q: String, _ i: Int, _ n: Int) -> String { """
    هذا الجزء \(i) من \(n) من ملف. استخرج منه ما يفيد في هذا الطلب: «\(q.prefix(200))».
    اكتب نقاطاً قصيرة: الأرقام والتواريخ والأسماء كما هي، والقرارات والالتزامات والمطلوب، وكل تناقض أو نقص أو رقم لا يستقيم. لا رأي ولا مقدمة ولا خاتمة.
    """ }
    static func redo(_ q: String, _ i: Int, _ n: Int) -> String { """
    هذا الجزء \(i) من \(n) من ملف. طبّق طلب صاحبك على هذا الجزء فقط: «\(q.prefix(300))».
    أعد نص الجزء كاملاً بعد التعديل، بلا حذف معلومة ولا إضافة معلومة، وبلا مقدمة ولا تعليق ولا ذكر لرقم الجزء. \(n > 1 ? "رتب ما في هذا الجزء فقط: لا تضف له خلاصة ولا خلفية ولا قسماً ليس فيه، ولا تكتب أن شيئاً غير موجود." : "") اجعل العناوين تبدأ بـ ## والقوائم بـ -، وأبق الأسماء والأرقام كما هي.
    """ }
    static func work(_ s: String) -> String { """
    من هذه الرسالة استخرج حتى 3 معلومات عمل ثابتة تفيد بعد شهور: شخص ودوره أو جهته، أو مشروع ومن المسؤول عنه، أو قاعدة عمل متكررة. ليست المواعيد ولا الطلبات العابرة.
    كل معلومة جملة قصيرة في سطر، من نص الرسالة فقط. إذا لا يوجد فاكتب: لا شيء
    الرسالة:
    \(s.prefix(5000))
    """ }
}
