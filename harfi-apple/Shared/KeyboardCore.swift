import UIKit

/// المكان الذي نكتب فيه: تطبيق آخر عبر الكيبورد، أو مربع التجربة داخل تطبيقنا
protocol KeyTarget: AnyObject {
    var before: String { get }
    var after: String { get }
    var selected: String { get }
    var plain: Bool { get }         // رابط أو بريد أو أرقام: بلا كلمات ولا تصحيح
    var noFix: Bool { get }         // خانة بحث أو اسم: كلمات مقترحة بلا تصحيح تلقائي
    var sentences: Bool { get }     // حرف كبير أول الجملة
    var returnTitle: String { get }
    var returnActive: Bool { get }
    var showGlobe: Bool { get }
    var fullAccess: Bool { get }
    func insert(_ s: String)
    func deleteBack()
    func move(_ n: Int)
    func nextKeyboard()
    func hide()
    var mailField: Bool { get }     // خانة إيميل أو اسم دخول
    var blind: Bool { get }         // في الخانة نص لكن التطبيق لا يعطينا إياه
}
extension KeyTarget {
    var mailField: Bool { false }
    var blind: Bool { false }
}

final class KeyboardCore: UIView, KeysDelegate {
    weak var target: KeyTarget? { didSet { sync() } }
    private(set) var cfg = Config()
    /// يُستدعى عند تغيير الإعداد من داخل الكيبورد
    var onConfig: ((Config) -> Void)?
    var onHeight: ((CGFloat) -> Void)?
    var systemDark = true { didSet { if oldValue != systemDark { restyle() } } }
    var compact = false { didSet { if oldValue != compact { apply(cfg) } } }
    var pad = false

    let keys = KeysView()
    private let bar = BarView()
    private let overlay = UIView()
    private(set) var panel: Panel?
    private let engine = Engine.shared
    private(set) var theme = Theme.black

    // حالة الكتابة
    private var ctx = ""                       // النص قبل المؤشر كما نعرفه
    private var touches: [(Float, Float)] = [] // مواضع اللمس للكلمة الحالية
    private var manualShift = false
    private var lastShiftTap = Date.distantPast
    private var lastSpace = Date.distantPast
    private var autoSpaced = false             // أضفنا مسافة بعد اقتراح
    private var glided = false                 // الكلمة الحالية جاءت من السحب
    private var glideAlternatives: [String] = []
    private var lastEdit = Date.distantPast
    private var resync: Timer?
    private var undo: (typed: String, put: String, tail: String)?
    private var rejected = Set<String>()       // كلمات رفض المستخدم تصحيحها الآن
    private var pending: Guess?                // التصحيح الجاهز عند المسافة
    private var generator = UIImpactFeedbackGenerator(style: .light)
    private(set) var clips = ClipBox()
    /// بحث الإيموجي يحوّل الكتابة إلى خانة البحث
    var search: EmojiSearch? { didSet { refreshBar() } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        semanticContentAttribute = .forceLeftToRight
        overlay.isUserInteractionEnabled = false
        [bar, keys, overlay].forEach(addSubview)
        keys.delegate = self
        keys.overlay = overlay
        bar.onPick = { [weak self] in self?.pick($0) }
        bar.onTools = { [weak self] in self?.keysTools() }
        bar.onCancelSearch = { [weak self] in self?.endSearch(reopen: true) }
        apply(Config())
    }
    required init?(coder: NSCoder) { fatalError() }

    // MARK: الإعداد والقياس
    func apply(_ c: Config) {
        let old = cfg
        cfg = c
        if !c.langs.contains(engine.lang.id) || !engine.ready { engine.use(c.langs.first ?? "ar") }
        keys.cfg = c
        keys.lang = engine.lang
        let s = CGFloat(c.height)
        keys.pitch = (compact ? 38 : pad ? 62 : 51) * s
        keys.numPitch = (compact ? 32 : pad ? 50 : 38) * s
        if old.clipboard != c.clipboard || clips.items.isEmpty { clips = SharedBox.clips() }
        restyle()
        onHeight?(wantedHeight)
        setNeedsLayout()
        keys.rebuild()
        engine.setCenters(keys.centers)
        refreshBar()
    }
    var barHeight: CGFloat { cfg.suggestions || search != nil ? (compact ? 36 : 42) : 6 }
    var wantedHeight: CGFloat { barHeight + (cfg.numberRow ? keys.numPitch : 0) + keys.pitch * 4 + 4 }

    func change(_ f: (inout Config) -> Void) {
        var c = cfg
        f(&c)
        c.updated = Date()
        apply(c)
        onConfig?(c)
    }

    private func restyle() {
        theme = Theme.of(cfg, systemDark: systemDark)
        backgroundColor = theme.bg
        keys.theme = theme
        bar.style(theme, cfg)
        overrideUserInterfaceStyle = theme.dark ? .dark : .light
        keys.setNeedsDisplay()
        panel?.restyle()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        bar.frame = CGRect(x: 0, y: 0, width: bounds.width, height: barHeight)
        bar.isHidden = !(cfg.suggestions || search != nil)
        let f = CGRect(x: 0, y: barHeight, width: bounds.width, height: max(0, bounds.height - barHeight - 4))
        if keys.frame != f { keys.frame = f; keys.rebuild(); engine.setCenters(keys.centers) }
        overlay.frame = bounds
        panel?.frame = bounds
    }

    private func reloadKeys() {
        keys.lang = engine.lang
        keys.showGlobe = target?.showGlobe ?? false
        keys.retTitle = search != nil ? (search!.gifs ? "بحث" : "") : target?.returnTitle ?? ""
        keys.retActive = target?.returnActive ?? false
        keys.glideAllowed = search == nil && !(target?.plain ?? false)
        keys.rebuild()
        engine.setCenters(keys.centers)
    }

    /// تغيّر النص أو المؤشر من خارجنا
    func sync(force: Bool = false) {
        let hidden = !force && !ctx.isEmpty && (target?.blind ?? false) && Date().timeIntervalSince(lastEdit) < 20
        let t = hidden ? ctx : target?.before ?? ""
        // بعض التطبيقات تعيد جزءاً من النص فقط، وبعضها يتأخر لحظة بعد الكتابة السريعة
        let same = t == ctx || (!t.isEmpty && ctx.hasSuffix(t)) || (!ctx.isEmpty && t.hasSuffix(ctx))
        if !same, !force, Date().timeIntervalSince(lastEdit) < 0.15 {
            resync?.invalidate()
            // يشمل مسح المربع بعد الإرسال
            resync = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: false) { [weak self] _ in self?.sync() }
            return
        }
        if same { if !t.isEmpty { ctx = t } } else {
            learnMail(TextOps.mailToken(ctx))
            ctx = t
            manualShift = false
            if touches.count != TextOps.lastWord(ctx).utf16.count { touches = [] }
            undo = nil
            glided = false
            autoSpaced = false
        }
        autoShift()
        reloadKeys()
        refreshBar()
    }

    func use(lang id: String) {
        if glided { finishGlide(); insert(" "); autoSpaced = true }
        engine.use(id)
        keys.page = .letters
        touches = []
        autoShift()
        reloadKeys()
        refreshBar()
    }
    var langID: String { engine.lang.id }

    // MARK: إدخال وحذف مع متابعة السياق
    private func insert(_ s: String) {
        ctx += s
        lastEdit = Date()
        target?.insert(s)
    }
    /// المؤشر يحذف حرفاً مع تشكيله أو التشكيل وحده بحسب التطبيق؛ نتحقق من الناتج بدل الافتراض
    private func erase(_ s: String) {
        guard !s.isEmpty, ctx.hasSuffix(s) else { return }
        let goal = String(ctx.dropLast(s.count))
        lastEdit = Date()
        for _ in s { target?.deleteBack() }
        let simple = s.unicodeScalars.count == s.count
        if !simple {
            var guardCount = 0
            while let now = target?.before, now.count > goal.count || (now.count == goal.count && now != goal), now.hasPrefix(goal.prefix(1)) || goal.isEmpty, guardCount < 8 {
                target?.deleteBack(); guardCount += 1
            }
        }
        ctx = goal
    }
    private func replaceWord(_ w: String, with n: String) {
        erase(w)
        insert(n)
    }

    private var word: String { TextOps.lastWord(ctx) }
    private var canSuggest: Bool { !(target?.plain ?? false) && search == nil }
    private var canFix: Bool { canSuggest && !(target?.noFix ?? false) }
    var suggestionCount: Int { bar.count }
    var suggestionTexts: [String] { bar.texts }
    func tapSuggestion(_ s: String) { bar.tap(text: s) }

    // MARK: الاختصارات والإيميلات
    /// اختصار ينتهي عند المؤشر، حتى لو كان رقماً أو رمزاً مثل 1
    private var shortcut: (typed: String, text: String)? {
        guard search == nil, !glided, !ctx.isEmpty else { return nil }
        for s in cfg.shortcuts where !s.key.isEmpty && !s.text.isEmpty && s.key.count <= ctx.count {
            let typed = String(ctx.suffix(s.key.count))
            guard typed.lowercased() == s.key.lowercased() else { continue }
            if typed == word { return (typed, s.text) }
            guard let b = ctx.dropLast(typed.count).last else { return (typed, s.text) }
            if b.isWhitespace || b == "\u{FFFC}" || b.unicodeScalars.allSatisfy({ $0.properties.generalCategory == .format }) { return (typed, s.text) }
        }
        return nil
    }
    private func mailGuesses() -> [Guess] {
        guard cfg.mailHelp, search == nil, !glided else { return [] }
        let field = target?.mailField ?? false, tok = TextOps.mailToken(ctx), low = tok.lowercased()
        guard field || tok.count >= 3 else { return [] }
        let mine = cfg.knownMails
        func whole(_ m: String) -> Guess { Guess(text: m, cost: 0, completion: true, over: tok, mail: true) }
        guard let at = low.firstIndex(of: "@") else {
            var hit = mine.filter { $0.lowercased().hasPrefix(low) }
            if low.count >= 3 {
                hit += mine.filter { m in !hit.contains(m) && m.lowercased().prefix { $0 != "@" }.split(whereSeparator: { "._-+".contains($0) }).contains { $0.hasPrefix(low) } }
            }
            return hit.prefix(field ? 3 : 2).map(whole)
        }
        let name = String(low[..<at]), dom = String(low[low.index(after: at)...])
        guard !name.isEmpty, !dom.contains("@") else { return [] }
        let saved = mine.filter { $0.lowercased().hasPrefix(low) && $0.lowercased() != low }.prefix(1)
        var doms: [String] = []
        for d in mine.compactMap({ $0.lowercased().split(separator: "@").last.map(String.init) }) + TextOps.mailDomains
        where d.hasPrefix(dom) && d != dom && !doms.contains(d) && !saved.contains(where: { $0.lowercased() == name + "@" + d }) { doms.append(d) }
        return saved.map(whole) + doms.prefix(3 - saved.count).map { Guess(text: "@" + $0, cost: 0, completion: true, over: "@" + dom, mail: true) }
    }
    /// يحفظ الإيميل بعد اكتماله ليقترحه المرة القادمة
    private func learnMail(_ raw: String) {
        guard cfg.mailHelp, cfg.learn, search == nil, raw.contains("@") else { return }
        var m = raw.lowercased()
        while m.hasSuffix(".") || m.hasSuffix("-") { m.removeLast() }
        guard TextOps.isMail(m), let d = m.split(separator: "@").last else { return }
        // «gmail.co» كتابة لم تكتمل
        if TextOps.mailDomains.contains(where: { $0.hasPrefix(d) && $0 != d }) { return }
        guard cfg.emails.first != m else { return }
        cfg.emails = [m] + cfg.emails.filter { $0.lowercased() != m }.prefix(29)
        cfg.updated = Date()
        onConfig?(cfg)
    }

    // MARK: الضغطات
    func keysFeedback() {
        if cfg.haptic, target?.fullAccess ?? true { generator.impactOccurred(intensity: 0.7); generator.prepare() }
        if cfg.sound { UIDevice.current.playInputClick() }
    }

    func keysTap(_ k: Key, at p: CGPoint) {
        if let s = search, handleSearch(k, s) { return }
        switch k.kind {
        case .char: type(k.value, at: keys.unitPoint(p))
        case .digit, .symbol, .punct: symbol(k.value)
        case .space: space()
        case .ret:
            commitWord(tail: "\n")
        case .shift: tapShift()
        case .mode:
            keys.page = keys.page == .letters ? .sym(0) : .letters
            keys.rebuild(); engine.setCenters(keys.page == .letters ? keys.centers : engine.centers)
        case .more:
            keys.page = keys.page == .sym(0) ? .sym(1) : .sym(0)
            keys.rebuild()
        case .lang: nextLang()
        case .globe: target?.nextKeyboard()
        case .emoji: open(EmojiPanel(core: self))
        case .delete: break
        }
    }

    private func type(_ s: String, at p: (Float, Float)?) {
        if glided { finishGlide(); insert(" ") }
        autoSpaced = false
        undo = nil
        if word.isEmpty { touches = [] }
        insert(s)
        if let p { touches.append(p) } else { touches = [] }
        manualShift = false
        if keys.shift == .on { keys.shift = .off; reloadKeys() }
        refreshBar()
    }

    private func symbol(_ s: String) {
        let ends = s.count == 1 && TextOps.enders.contains(Character(s))
        if ends, autoSpaced, ctx.hasSuffix(" ") {   // «كلمة ،» ← «كلمة، »
            erase(" ")
            insert(s + " ")
            autoSpaced = false
            autoShift(); refreshBar()
            return
        }
        if s.count == 1, Character(s).isLetter { type(s, at: nil); return }
        if s == "'" || s == "-" || s.unicodeScalars.allSatisfy({ (0x64B...0x652).contains($0.value) }) { type(s, at: nil); return }
        commitWord(tail: s)
        if s.unicodeScalars.count > 1 || !ends { return }
        if keys.page != .letters, s != ":" { keys.page = .letters; reloadKeys() }
    }

    private func space() {
        if keys.page != .letters { keys.page = .letters; reloadKeys() }
        if cfg.doubleSpace, Date().timeIntervalSince(lastSpace) < 0.45, ctx.hasSuffix(" "), let c = ctx.dropLast().last, c.isLetter || c.isNumber || c == ")" , canFix {
            erase(" ")
            insert(". ")
            lastSpace = .distantPast
            autoShift(); refreshBar()
            return
        }
        if autoSpaced, ctx.hasSuffix(" ") { autoSpaced = false; lastSpace = Date(); return }   // المسافة موجودة أصلاً
        lastSpace = Date()
        commitWord(tail: " ")
    }

    /// نهاية الكلمة: اختصار، ثم تصحيح، ثم تعلّم
    private func commitWord(tail: String) {
        // الاختصار الرقمي يتحول بالمسافة فقط، حتى لا يتغير «12» ولا رد «1» عند الإرسال
        let sc = shortcut.flatMap { s in !rejected.contains(s.typed) && (tail == " " || s.typed == word) ? s : nil }
        let w = sc?.typed ?? word, prev = TextOps.previous(ctx, current: w)
        let mail = TextOps.mailToken(ctx)
        // داخل إيميل أو اسم مستخدم: لا تصحيح ولا تعلّم كلمة
        let inMail = mail.contains("@") || ["@", "_"].contains(tail) || (tail.count == 1 && tail.first!.isNumber)
        if tail == " " || tail == "\n" { learnMail(mail) }
        undo = nil
        var put = w
        if !w.isEmpty, search == nil {
            if let sc, !inMail { put = sc.text }
            else if glided { put = w }
            else if canFix, !inMail, cfg.autocorrect, !rejected.contains(w) {
                // المقترح محسوب مسبقاً لهذه الكلمة نفسها
                if let g = pending { put = g.text }
            }
        }
        if put != w {
            replaceWord(w, with: put)
            undo = (w, put, tail)
        } else if cfg.learn, canFix, !inMail, !w.isEmpty { engine.learn(w, after: prev) }
        rejected.remove(w)
        insert(tail)
        touches = []
        glided = false
        autoSpaced = false
        pending = nil
        autoShift()
        refreshBar()
    }

    // MARK: الحذف
    func keysDelete(word whole: Bool) {
        if let s = search { s.query = String(s.query.dropLast(whole ? s.query.count : 1)); refreshBar(); return }
        autoSpaced = false
        if !whole, let u = undo {   // تراجع عن التصحيح
            undo = nil
            if ctx.hasSuffix(u.put + u.tail) {
                erase(u.put + u.tail)
                insert(u.typed)
                rejected.insert(u.typed)
                if cfg.learn, !cfg.shortcuts.contains(where: { $0.key.lowercased() == u.typed.lowercased() }) { engine.learn(u.typed, after: "", force: true) }
                touches = []
                refreshBar()
                return
            }
        }
        if !(target?.selected ?? "").isEmpty { target?.deleteBack(); ctx = target?.before ?? ""; refreshBar(); return }
        if whole || glided {
            var n = String(ctx.reversed().prefix { $0 == " " })
            let rest = ctx.dropLast(n.count)
            let w = TextOps.lastWord(String(rest))
            n = (w.isEmpty ? String(rest.suffix(1)) : w) + n
            if n.isEmpty { target?.deleteBack(); ctx = target?.before ?? "" } else { erase(n) }
            touches = []
            glided = false
        } else {
            target?.deleteBack()
            if !ctx.isEmpty { ctx.removeLast() }
            if !touches.isEmpty { touches.removeLast() }
            if touches.count != word.utf16.count { touches = [] }
        }
        refreshBar()
    }
    func keysDeleteEnded() {
        if search == nil, !(target?.blind ?? false) { ctx = target?.before ?? ctx }
        autoShift()
        refreshBar()
    }

    // MARK: الضغطة الطويلة والمؤشر واللغة
    func keysAlt(_ text: String, of k: Key) {
        if let s = search { s.query += text; refreshBar(); return }
        keysFeedback()
        if k.kind == .char, text.count <= 2, text.allSatisfy({ $0.isLetter }) { type(text, at: nil) } else { symbol(text) }
    }
    func keysCursor(_ steps: Int) {
        guard search == nil else { return }
        // في النص العربي حركة الإصبع يساراً تعني إلى الأمام
        let rtl = TextOps.isArabic(String(ctx.suffix(12))) || (ctx.isEmpty && engine.lang.rtl)
        target?.move(rtl ? -steps : steps)
        ctx = target?.before ?? ""
        touches = []; undo = nil; glided = false; autoSpaced = false
    }
    var keysLangMenu: [(id: String, title: String)] {
        var m = cfg.langs.map { (id: $0, title: Layouts.get($0).name) }
        m.append((id: "", title: "كيبورد آخر"))
        return m
    }
    func keysLang(_ id: String) {
        keysFeedback()
        if id.isEmpty { target?.nextKeyboard() } else { use(lang: id); remember(id) }
    }
    private func nextLang() {
        let l = cfg.langs, i = l.firstIndex(of: engine.lang.id) ?? -1
        let id = l[(i + 1) % l.count]
        use(lang: id); remember(id)
    }
    private func remember(_ id: String) { UserDefaults.standard.set(id, forKey: "lang") }

    private func tapShift() {
        let quick = Date().timeIntervalSince(lastShiftTap) < 0.35
        lastShiftTap = Date()
        if keys.shift == .caps { keys.shift = .off }
        else if quick, engine.lang.cased { keys.shift = .caps }
        else { keys.shift = keys.shift == .off ? .on : .off }
        manualShift = true
        reloadKeys()
    }
    private func autoShift() {
        guard keys.shift != .caps else { return }
        if manualShift { return }
        let want: Bool = {
            guard engine.lang.cased, cfg.autoCap, target?.sentences ?? true, search == nil else { return false }
            let t = ctx.reversed().drop { $0 == " " }
            guard let c = t.first else { return true }
            if c == "\n" { return true }
            return ".!?؟…".contains(c) && ctx.hasSuffix(" ")
        }()
        let s: ShiftState = want ? .on : .off
        if keys.shift != s { keys.shift = s; reloadKeys() }
    }

    // MARK: السحب
    func keysGlide(_ path: [(Float, Float)]) {
        guard search == nil else { return }
        let prev: String = {
            if glided { return word }
            let w = word
            return w.isEmpty ? TextOps.previous(ctx, current: "") : w
        }()
        var r = engine.glide(path, prev: prev)
        guard let first = r.first else { return }
        if glided { finishGlide() }
        if let l = ctx.last, !l.isWhitespace, l != "(", l != "«", l != "\n" { insert(" ") }
        if keys.shift != .off { r = r.map { keys.shift == .caps ? $0.uppercased() : $0.prefix(1).uppercased() + $0.dropFirst() } }
        insert(keys.shift == .off ? first : r[0])
        glided = true
        glideAlternatives = Array(r.prefix(4))
        touches = []
        undo = nil
        autoSpaced = false
        if keys.shift == .on { keys.shift = .off; reloadKeys() }
        refreshBar()
    }
    private func finishGlide() {
        if cfg.learn { let w = word; engine.learn(w, after: TextOps.previous(ctx, current: w)) }
        glided = false
        glideAlternatives = []
    }

    // MARK: الاقتراحات
    func refreshBar() {
        pending = nil
        if let s = search { bar.search(s.query, s.results(), hint: s.hint); return }
        let plain = !canSuggest
        let w = word
        let rtl = engine.lang.rtl
        let sc = shortcut.map { [Guess(text: $0.text, cost: 0, completion: false, correction: true, over: $0.typed, mail: TextOps.isMail($0.text))] } ?? []
        // رفض الاختصار يخص المرة الحالية فقط
        if sc.isEmpty { rejected.subtract(cfg.shortcuts.map(\.key)) }
        let mails = mailGuesses().filter { m in !sc.contains { $0.text == m.text } }
        if plain || (!cfg.suggestions && !cfg.autocorrect) || TextOps.mailToken(ctx).contains("@") || (w.isEmpty && !(sc + mails).isEmpty) {
            bar.show(Array((sc + mails).prefix(3)), rtl: rtl)
            return
        }
        if glided {
            bar.show(glideAlternatives.prefix(3).map { Guess(text: $0, cost: 0, completion: false, correction: $0 == w) }, rtl: engine.lang.rtl)
            return
        }
        if w.isEmpty {
            guard cfg.predict, cfg.suggestions else { bar.show([]); return }
            let p = TextOps.previous(ctx, current: "")
            // بعد فاصلة أو رقم لا نخمّن بداية جملة
            if p.isEmpty, let l = ctx.last(where: { $0 != " " }), l != "\n", !".!?؟".contains(l) { bar.show([]); return }
            var n = engine.next(after: p, max: 3)
            if keys.shift != .off, engine.lang.cased { n = n.map { $0.prefix(1).uppercased() + $0.dropFirst() } }
            bar.show(n.map { Guess(text: $0, cost: 0, completion: true) }, rtl: engine.lang.rtl)
            return
        }
        let prev = TextOps.previous(ctx, current: w)
        let list = engine.guesses(w, prev: prev, touches: touches.count == w.utf16.count ? touches : nil, strength: canFix && cfg.autocorrect && !rejected.contains(w) ? cfg.strength : 0)
        pending = list.first { $0.correction && $0.text != w }
        var show = sc
        if let p = pending, show.isEmpty { show = [p, Guess(text: w, cost: 0, completion: false, literal: true)] }
        for g in list where show.count < 3 && !show.contains(where: { $0.text == g.text }) { show.append(g) }
        if show.isEmpty { show = [Guess(text: w, cost: 0, completion: false, literal: true)] }
        if !mails.isEmpty {   // كلمة واحدة ثم الإيميلات
            bar.show(Array((show.prefix(1) + mails).prefix(3)), rtl: rtl)
            return
        }
        if cfg.emojiSuggest, let e = Emoji.shared.forWord(engine.low(w)) {
            if show.count > 2 { show.removeLast() }
            show.append(Guess(text: e, cost: 0, completion: false, emoji: true))
        }
        bar.show(Array(show.prefix(3)), rtl: engine.lang.rtl)
    }

    private func pick(_ g: Guess) {
        keysFeedback()
        if let s = search { insertPlain(g.text); s.used(g.text); return }
        if let old = g.over {
            undo = nil
            replaceWord(old, with: g.text)
            learnMail(TextOps.mailToken(ctx))
            touches = []; glided = false; autoSpaced = false
            // لا مسافة بعد الإيميل: خانات الدخول ترفضها
            if cfg.spaceAfterPick, !g.mail, canSuggest { insert(" "); autoSpaced = true }
            autoShift()
            refreshBar()
            return
        }
        let w = word, prev = TextOps.previous(ctx, current: w)
        undo = nil
        if g.emoji {
            if ctx.hasSuffix(" ") || ctx.isEmpty { insert(g.text) } else { insert(" " + g.text) }
            glided = false; touches = []
            refreshBar()
            return
        }
        if g.literal { rejected.insert(w); if cfg.learn, canFix { engine.learn(w, after: prev, force: true) } }
        else if cfg.learn, canFix { engine.learn(g.text, after: prev) }
        if g.text != w { replaceWord(w, with: g.text) }
        if glided { glideAlternatives.removeAll { $0 == g.text }; glideAlternatives.insert(g.text, at: 0) }
        if cfg.spaceAfterPick {
            insert(" ")
            autoSpaced = true
            glided = false
        }
        touches = []
        autoShift()
        refreshBar()
    }

    // MARK: اللوحات
    func open(_ p: Panel?) {
        keys.cancelAll()
        panel?.removeFromSuperview()
        panel = p
        guard let p else { return }
        p.frame = bounds
        p.restyle()
        addSubview(p)
        p.setNeedsLayout()
    }
    func closePanel() { open(nil); sync() }
    func keysTools() { open(ToolsPanel(core: self)) }

    /// إدراج من اللوحات (رد جاهز، إيموجي، حافظة)
    func insertPlain(_ s: String) {
        glided = false; undo = nil; touches = []; autoSpaced = false
        insert(s)
    }
    func deletePlain() { target?.deleteBack(); ctx = target?.before ?? "" }
    var text: String { ctx }
    func replaceTail(_ old: String, with new: String) { undo = nil; glided = false; erase(old); insert(new); touches = [] }

    // MARK: البحث في الإيموجي
    func beginSearch(gifs: Bool = false) {
        open(nil)
        let s = EmojiSearch()
        s.gifs = gifs
        search = s
        keys.shift = .off
        reloadKeys()
        onHeight?(wantedHeight)
        setNeedsLayout()
    }
    func endSearch(reopen: Bool) {
        let old = search
        search = nil
        reloadKeys()
        onHeight?(wantedHeight)
        setNeedsLayout()
        if old?.gifs == true { open(GifPanel(core: self, query: reopen ? "" : old!.query.trimmingCharacters(in: .whitespaces))) }
        else if reopen { open(EmojiPanel(core: self)) } else { sync() }
    }
    private func handleSearch(_ k: Key, _ s: EmojiSearch) -> Bool {
        switch k.kind {
        case .char, .digit, .symbol, .punct: s.query += k.value
        case .space: s.query += " "
        case .ret, .emoji: endSearch(reopen: k.kind == .emoji); return true
        default: return false
        }
        refreshBar()
        return true
    }

    // MARK: الحافظة
    func capture(force: Bool) {
        guard cfg.clipboard, target?.fullAccess ?? false, force || cfg.clipAuto else { return }
        let pb = UIPasteboard.general, d = UserDefaults.standard
        guard pb.hasStrings, force || d.integer(forKey: "pbCount") != pb.changeCount else { return }
        d.set(pb.changeCount, forKey: "pbCount")
        guard let s = pb.string, !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, s.count < 5000 else { return }
        saveClips { items in
            let pinned = items.first { $0.text == s }?.pinned ?? false
            items.removeAll { $0.text == s }
            items.insert(ClipItem(text: s, pinned: pinned), at: 0)
        }
    }
    func saveClips(_ f: (inout [ClipItem]) -> Void) {
        f(&clips.items)
        let pins = clips.items.filter(\.pinned)
        clips.items = pins + clips.items.filter { !$0.pinned }.prefix(max(0, 50 - pins.count))
        clips.updated = Date()
        SharedBox.save(clips)
    }

    func appeared() {
        clips = SharedBox.clips()
        rejected = []
        open(nil)
        search = nil
        keys.page = .letters
        keys.shift = .off
        manualShift = false
        if let l = UserDefaults.standard.string(forKey: "lang"), cfg.langs.contains(l) { engine.use(l) }
        engine.reload()
        generator.prepare()
        ctx = ""
        capture(force: false)
        sync()
    }
    func disappeared() { learnMail(TextOps.mailToken(ctx)); keys.cancelAll(); engine.flush() }
}
