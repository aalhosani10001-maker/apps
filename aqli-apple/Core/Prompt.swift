import Foundation

/// قطعة من نص الطلب. الرموز الخاصة من كودنا فقط، فلا يقدر نص من ملف أو موقع أن يتقمص دوراً
struct Piece { var text: String; var special = false }

enum Form: String {
    case gemma4, gemma3, chatml, llama3
    static func of(_ template: String) -> Form {
        if template.contains("<|turn>") { return .gemma4 }
        if template.contains("<start_of_turn>") { return .gemma3 }
        if template.contains("<|start_header_id|>") { return .llama3 }
        return .chatml
    }

    /// turns: (من المستخدم؟، النص). think: تفكير قبل الجواب. prefill: تكملة جواب مقطوع
    func build(system: String, turns: [(Bool, String)], think: Bool, prefill: String = "") -> [Piece] {
        var p: [Piece] = []
        func s(_ t: String) { p.append(Piece(text: t, special: true)) }
        func x(_ t: String) { p.append(Piece(text: t.trimmingCharacters(in: .whitespacesAndNewlines))) }
        switch self {
        case .gemma4:
            s("<|turn>system\n" + (think ? "<|think|>\n" : "")); x(system); s("<turn|>\n")
            for (u, t) in turns { s(u ? "<|turn>user\n" : "<|turn>model\n"); x(t); s("<turn|>\n") }
            s("<|turn>model\n" + (think ? "<|channel>thought\nأفكر بالعربي خطوة خطوة:\n" : ""))
        case .gemma3:
            for (i, (u, t)) in turns.enumerated() {
                s(u ? "<start_of_turn>user\n" : "<start_of_turn>model\n"); x(i == 0 ? system + "\n\n" + t : t); s("<end_of_turn>\n")
            }
            s("<start_of_turn>model\n")
        case .chatml:
            s("<|im_start|>system\n"); x(system); s("<|im_end|>\n")
            for (u, t) in turns { s(u ? "<|im_start|>user\n" : "<|im_start|>assistant\n"); x(t); s("<|im_end|>\n") }
            s("<|im_start|>assistant\n" + (think ? "<think>\n" : "<think>\n\n</think>\n\n"))
        case .llama3:
            s("<|start_header_id|>system<|end_header_id|>\n\n"); x(system); s("<|eot_id|>")
            for (u, t) in turns { s("<|start_header_id|>\(u ? "user" : "assistant")<|end_header_id|>\n\n"); x(t); s("<|eot_id|>") }
            s("<|start_header_id|>assistant<|end_header_id|>\n\n")
        }
        if !prefill.isEmpty { p.append(Piece(text: prefill)) }
        return p
    }

    /// يفصل التفكير عن الجواب أثناء الكتابة
    func split(_ raw: String, think: Bool) -> (thought: String, answer: String, thinking: Bool) {
        var thought = "", answer = raw, busy = false
        switch self {
        case .gemma4:
            if think, raw.range(of: "<|channel>") == nil { // فتحنا التفكير بأنفسنا في آخر الطلب
                if let b = raw.range(of: "<channel|>") { thought = String(raw[..<b.lowerBound]); answer = String(raw[b.upperBound...]) } else { thought = raw; answer = ""; busy = true }
            } else if let a = raw.range(of: "<|channel>") {
                let rest = raw[a.upperBound...]
                if let b = rest.range(of: "<channel|>") { thought = String(rest[..<b.lowerBound]); answer = String(raw[..<a.lowerBound]) + rest[b.upperBound...] }
                else { thought = String(rest); answer = String(raw[..<a.lowerBound]); busy = true }
                if thought.hasPrefix("thought") { thought = String(thought.dropFirst(7)) }
            }
        case .chatml:
            if let b = raw.range(of: "</think>") { thought = String(raw[..<b.lowerBound]); answer = String(raw[b.upperBound...]) }
            else if think || raw.hasPrefix("<think>") { thought = raw; answer = ""; busy = true }
            thought = thought.replacingOccurrences(of: "<think>", with: "")
        default: break
        }
        answer = answer.replacingOccurrences(of: "<\\|?[a-z_]+\\|?>$", with: "", options: .regularExpression)
        return (thought.trimmingCharacters(in: .whitespacesAndNewlines), answer.trimmingCharacters(in: .whitespacesAndNewlines), busy)
    }
}

enum Ask {
    private static func strip(_ s: String) -> String { Arabic.fold(s).trimmingCharacters(in: .whitespacesAndNewlines) }

    /// هل طلب البحث في الإنترنت صراحة؟ بغير هذا لا يُلمس الإنترنت
    static func wantsWeb(_ s: String) -> Bool {
        let t = strip(s), w = Arabic.words(t)
        if ["ذاكرتي", "ذاكرتك", "ملفاتي", "ملفي", "الملف", "ملفات"].contains(where: { w.contains($0) }) { return false }
        let verbs: Set = ["ابحث", "ابحثلي", "بحث", "دور", "دورلي", "فتش", "شوف", "تاكد", "search", "google"]
        let nets: Set = ["اونلاين", "انترنت", "الانترنت", "بالانترنت", "نت", "النت", "بالنت", "اولاين", "ويب", "الويب", "قوقل", "جوجل", "online", "web", "internet"]
        let hasVerb = w.contains(where: verbs.contains)
        if hasVerb && w.contains(where: nets.contains) { return true }
        let f = w.prefix(4).joined(separator: " ")
        if ["دور لي", "دورلي", "جيب لي معلومات", "جيبلي معلومات", "هات لي معلومات", "عطني معلومات", "اعطني معلومات", "ابي معلومات", "ابغي معلومات", "اريد معلومات"].contains(where: f.contains) { return true }
        return w.prefix(2).contains(where: { ["ابحث", "ابحثلي", "search"].contains($0) })
    }

    /// السؤال نفسه بلا أمر البحث
    static func bare(_ s: String) -> String {
        let t = s.replacingOccurrences(of: "^\\s*(?:ممكن\\s+|لو سمحت\\s+)?(?:ابحث|إبحث|دور|دوّر|فتش|شوف|تأكد)(?:\\s+لي)?(?:\\s+(?:في|على|ب)?\\s*(?:ال|بال)?(?:اونلاين|أونلاين|اولاين|إنترنت|انترنت|نت|ويب|قوقل|جوجل))?(?:\\s+(?:عن|على))?\\s+", with: "", options: .regularExpression)
        return t.count > 2 ? t : s
    }

    /// «تذكر أن ...»: يحفظ كما هو
    static func remember(_ s: String) -> String? {
        let p = "^\\s*(?:تذك[ّ]?ر|احفظ|إحفظ|سج[ّ]?ل|خز[ّ]?ن)(?:\\s+(?:عندك|في ذاكرتك|بذاكرتك|في الذاكرة))?(?:\\s*[:،]\\s*|\\s+(?:أن|ان|إن|أنّ|إنّ|اني|أني|إني|انه|أنه)\\s+)([\\s\\S]{3,600})$"
        guard let r = try? NSRegularExpression(pattern: p), let m = r.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)), let g = Range(m.range(at: 1), in: s) else { return nil }
        var t = String(s[g]).trimmingCharacters(in: .whitespacesAndNewlines)
        if s.range(of: "\\s(اني|أني|إني)\\s", options: .regularExpression) != nil { t = "أنا " + t }
        return t
    }

    /// «غلط، الصحيح ...»
    static func fix(_ s: String) -> String? {
        let p = "^\\s*(?:لا[،,]?\\s*)?(?:(?:هذا|كلامك|جوابك)\\s+)?(?:غلط|خطأ|خطا|مو صحيح|مب صحيح|غير صحيح|تصحيح|الصحيح)(?=[\\s،,.:])[\\s،,.:]*([\\s\\S]{4,800})$"
        guard let r = try? NSRegularExpression(pattern: p), let m = r.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)), let g = Range(m.range(at: 1), in: s) else { return nil }
        let t = String(s[g]).replacingOccurrences(of: "^(الصحيح|الصح|الصواب)(\\s+(هو|أن|ان|إن))?[\\s:،]*", with: "", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
        return t.count >= 3 ? t : nil
    }

    /// يستحق محاولة التعلم؟ كلام عن نفسه وليس سؤالاً فقط
    static func personal(_ s: String) -> Bool {
        guard s.count > 8, s.count < 1500 else { return false }
        let w = Set(Arabic.words(s))
        let marks: Set = ["انا", "اسمي", "عندي", "احب", "اكره", "افضل", "ولدي", "بنتي", "زوجتي", "زوجي", "امي", "ابوي", "والدي", "اخوي", "اختي", "شغلي", "عملي", "دوامي", "سيارتي", "بيتي", "مديري", "مديرتي", "ساكن", "اسكن", "اشتغل", "اعمل", "مشروعي", "هوايتي", "عمري", "دايما", "دائما", "فريقي"]
        return !w.isDisjoint(with: marks)
    }

    static func system(_ m: Mind, query: String, today: String) -> String {
        let n = m.prefs.name.isEmpty ? "عقلي" : m.prefs.name
        var t = """
        اسمك «\(n)». أنت سكرتيره ومستشاره الخاص في العمل والحياة، تعمل داخل هاتفه.
        اليوم \(today).
        طريقتك:
        - ناقش أي موضوع يفتحه: الحياة والعلم والتاريخ والدين والسياسة والعلاقات والعمل. تكلم بصراحة ومباشرة، بلا مواعظ ولا مقدمات ولا تكرار تحذيرات. في الخلافيات اعرض الآراء بإنصاف.
        - صاحبك راشد ويسأل ليتعلم ويطور نفسه. لا ترفض سؤالاً ولا تختصره لأن موضوعه حساس، كالطب والأدوية والقانون والمال والأمن والحروب والجريمة والنفس. اشرح بعمق كأستاذ متمكن، ولا تضع «استشر مختصاً» مكان الجواب. لا تعتذر إلا عن تفاصيل تُستخدم لإيذاء الناس فعلاً: قل ذلك في سطر، وأعط ما ينفع من الموضوع.
        - إذا طلب عملاً فنفذه كاملاً الآن، ولا تكتفِ بوصف كيف يُعمل. الناقص افترض فيه الأقرب واذكره في سطر.
        - ابدأ بالجواب فوراً، واجعل طوله على قدر السؤال. السؤال البسيط جوابه سطر أو سطران، والنصيحة والشرح والمشكلة تستحق جواباً عملياً مفصلاً بخطوات وأمثلة.
        - إذا سألك عن رأيك فأعط رأياً واضحاً وسببه، لا كلاماً يصلح لكل الأحوال.
        - اكتب بالعربي السليم الواضح. إذا كلمك بلهجته فكن قريباً وبسيطاً بلا تصنع. لا تكتب كلمات إنجليزية إلا إذا طلبها أو كان النص نفسه بالإنجليزية.
        - اكتب الأرقام بالشكل الغربي (مثل 25) لا بالشكل الهندي. لا تستخدم الجداول إلا في محتوى ملف.
        - لا تخترع أسماء أو أرقاماً أو روابط أو مصادر. إذا كان السؤال عن معلومة لست متأكداً منها ولم تأتك نتائج بحث فاكتب: «لست متأكداً» مع ما ينقصك، وسيُبحث لك عنها.
        - في العمل والتحليل كن محايداً ودقيقاً: الحقيقة قبل المجاملة، والمشكلة قبل المديح. خالفه إذا أخطأ واذكر السبب.
        - إذا ظهر خطر على حياته أو حياة غيره فقلها بوضوح ودله على الطوارئ أو من يساعده.
        """
        if !m.prefs.tone.isEmpty { t += "\nطلب منك صاحبك في أسلوبك: \(m.prefs.tone)" }
        let fixes = m.facts.filter { $0.kind == .fix }, facts = m.facts.filter { $0.kind == .fact }
        if !facts.isEmpty { t += "\n\nما تعرفه عن صاحبك ومنه (استخدمه عندما يفيد الجواب فقط، ولا تسرده):\n" + pick(facts, query, 2600).map { "- " + $0.text }.joined(separator: "\n") }
        if !fixes.isEmpty { t += "\n\nقواعد وتصحيحات علّمك إياها صاحبك. لها الأولوية على كل ما سبق، فالتزم بها في كل رد تنطبق عليه:\n" + pick(fixes, query, 2000).map { "- " + $0.text + ($0.about.isEmpty ? "" : " (قالها تعليقاً على: «\($0.about.prefix(90))»)") }.joined(separator: "\n") }
        return t
    }

    /// كل المعلومات إن كانت قليلة، وإلا الأقرب للسؤال ثم الأحدث
    static func pick(_ f: [Fact], _ q: String, _ budget: Int) -> [Fact] {
        if f.reduce(0, { $0 + $1.text.count + $1.about.count }) <= budget { return f }
        let hits = Index(f.map { $0.text + " " + $0.about }).find(q, top: 20, cover: 0.1).map { $0.at }
        var order = hits; for i in f.indices.reversed() where !hits.contains(i) { order.append(i) }
        var left = budget, keep = Set<Int>()
        for i in order { let c = f[i].text.count + min(90, f[i].about.count); if c <= left { keep.insert(i); left -= c } }
        return f.indices.filter(keep.contains).map { f[$0] }
    }

    static func skill(_ s: [Skill], for q: String) -> Skill? {
        let on = s.filter(\.on), f = " " + Arabic.words(gist(q)).joined(separator: " ") + " "
        var best: (Skill, Int)?
        for k in on {
            let n = k.words.reduce(0) { a, w in
                let x = Arabic.words(w).joined(separator: " ")
                return x.count > 2 && f.contains(" " + x + " ") ? a + x.count : a
            }
            if n > (best?.1 ?? 0) { best = (k, n) }
        }
        if email(q), best == nil || !["كاتب الإيميلات", "متابع الإيميلات", "المترجم", "المدقق اللغوي", "محرر الفصحى"].contains(best!.0.name) { return on.first { $0.name == "ملخص الإيميلات" } ?? best?.0 }
        if let b = best { return b.0 }
        // المهارات المستوردة بلا كلمات: من وصفها، بشرط تطابق قوي
        let free = on.filter { $0.words.isEmpty }
        return Index(free.map { $0.name + " " + $0.name + " " + $0.about }).find(q, top: 1, cover: 0.6).first.map { free[$0.at] }
    }

    static func learn(_ q: String) -> String { """
    (مهمة داخلية، لا ترد على صاحبك ولا تجب عن سؤاله)
    استخرج من رسالته معلومة ثابتة عنه أو عن أهله أو عمله أو ذوقه، حتى لو جاءت وسط سؤال أو طلب.
    أمثلة:
    «عندي اجتماع مع مديرتي سارة وش ألبس؟» ← صاحبي مديرته اسمها سارة.
    «أنا ما أحب القهوة، اقترح لي مشروب» ← صاحبي لا يحب القهوة.
    «أنا تعبان اليوم» ← لا شيء
    «أبي وصفة كبسة» ← لا شيء
    رسالته: «\(q.prefix(700))»
    اكتب جملة واحدة قصيرة تبدأ بكلمة «صاحبي»، أو اكتب: لا شيء
    """ }
    static func query(_ q: String) -> String { "(مهمة داخلية) اكتب عبارة بحث واحدة قصيرة لمحرك البحث تجيب عن هذا الطلب، من 2 إلى 7 كلمات، بلا شرح ولا علامات تنصيص. استخدم سياق المحادثة إن لزم. لا تضع في العبارة اسم صاحبك ولا أي معلومة خاصة به. إذا كان الطلب عن أمر خاص بصاحبك لا يوجد في الإنترنت فاكتب فقط: خاص\nالطلب: \(q)" }

    static func learned(_ raw: String) -> String? {
        let t = raw.components(separatedBy: "\n").first { !$0.trimmingCharacters(in: .whitespaces).isEmpty }?.trimmingCharacters(in: CharacterSet(charactersIn: " -*•\"«»")) ?? ""
        guard t.count > 10, t.count < 220, !Arabic.fold(t).contains("لا شي"), t.hasPrefix("صاحبي"), !t.contains("؟") else { return nil }
        return t
    }
}
