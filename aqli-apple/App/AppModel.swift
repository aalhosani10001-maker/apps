import SwiftUI
import UIKit
import UserNotifications

@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()
    enum Brain: Equatable { case none, loading, ready, failed(String) }

    @Published var mind = Mind() { didSet { saveMind(); if ready, mind.todos != oldValue.todos { Remind.sync(mind.todos) } } }
    @Published var chats: [Chat] = []
    @Published var chat = Chat()
    @Published var brain = Brain.none
    @Published var tab = 0
    @Published var toast: String? { didSet { if let t = toast { Task { try? await Task.sleep(for: .seconds(3.5)); if self.toast == t { self.toast = nil } } } } }
    // الجواب الجاري
    @Published var busy = false
    @Published var live: Msg?
    @Published var status = ""
    @Published var web = false
    @Published var think = false
    /// الرسالة التالية للذكاء الأقوى المربوط
    @Published var strong = false
    private var far: Task<Void, Never>?

    /// الذكاءات المربوطة. المفاتيح في خزنة الآيفون وحدها، ولا تدخل ملف النسخة
    @Published var friends: [Friend] = [] { didSet { if ready { Friends.list = friends; Keys.save(friends) } } }

    let engine = Engine()
    private(set) var log: [String] = []
    private var ready = false, loaded = ""
    private let root: URL
    private var mindFile: URL { root.appendingPathComponent("mind.json") }
    private var chatDir: URL { root.appendingPathComponent("chats") }
    static let args = ProcessInfo.processInfo.arguments

    private init() {
        root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Aqli")
        try? FileManager.default.createDirectory(at: chatDir, withIntermediateDirectories: true)
        var m: Mind?
        if let d = try? Data(contentsOf: mindFile) {
            m = try? JSONDecoder().decode(Mind.self, from: d)
            if m == nil { try? d.write(to: root.appendingPathComponent("mind-broken.json")); note("ملف الذاكرة لم يُقرأ وحُفظت نسخة منه") }
        }
        var saved: Snapshot?
        if m == nil, let v = Vault.load() { saved = v; m = v.mind; m?.prefs.model = ""; m?.prefs.welcomed = false; back = true; note("استُرجعت الذاكرة من خزنة الآيفون") }
        mind = Self.fresh(m ?? Mind(), first: m == nil)
        ready = true
        for f in (try? FileManager.default.contentsOfDirectory(at: chatDir, includingPropertiesForKeys: nil)) ?? [] {
            if let d = try? Data(contentsOf: f), let c = try? JSONDecoder().decode(Chat.self, from: d) { chats.append(c) }
        }
        if let s = saved { for c in s.chats where !chats.contains(where: { $0.id == c.id }) { chats.append(c); keepChat(c) } }
        chats.sort { $0.at > $1.at }
        if let c = chats.first, Date().timeIntervalSince(c.at) < 6 * 3600 { chat = c }
        if Self.args.contains("-end") || Self.args.contains("-friends") { tab = 4 }
        if let i = Self.args.firstIndex(of: "-tab"), Self.args.indices.contains(i + 1) { tab = Int(Self.args[i + 1]) ?? 0 }
        #if DEBUG
        if Self.args.contains("-demo") { Demo.fill(self) }
        #endif
        if mind.prefs.model.isEmpty || !Downloads.shared.has(mind.prefs.model) { mind.prefs.model = Downloads.shared.files.first ?? "" }
        Watch.start()
        friends = Keys.load(); Friends.list = friends; Seek.engine = Keys.engine()
        Seek.file = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appendingPathComponent("search.json")
        UNUserNotificationCenter.current().delegate = Notices.shared
        Remind.sync(mind.todos)
        Web.render = { await Browser.read($0) }
        saveMind()
        loadBrain()
    }

    /// المهارات والمعرفة المدمجة: تتجدد مع كل نسخة، ويبقى اختيار المستخدم بإيقافها أو تعديلها
    private static func fresh(_ old: Mind, first: Bool) -> Mind {
        var m = old
        let files = Bundle.main.urls(forResourcesWithExtension: "md", subdirectory: "skills") ?? []
        let base = files.sorted { $0.lastPathComponent < $1.lastPathComponent }.compactMap { u -> Skill? in
            guard let d = try? Data(contentsOf: u), var s = SkillFile.load(d, file: u.lastPathComponent).first else { return nil }
            s.builtin = true; s.id = "base." + u.deletingPathExtension().lastPathComponent; return s
        }
        let gone = Set(UserDefaults.standard.stringArray(forKey: "gone") ?? [])
        for s in base where !gone.contains(s.id) {
            if let i = m.skills.firstIndex(where: { $0.id == s.id }) { if m.skills[i].builtin { let on = m.skills[i].on; m.skills[i] = s; m.skills[i].on = on } }
            else { m.skills.append(s) }
        }
        if first {
            m.facts = [Fact(text: "اسم صاحبي عبدالعزيز"), Fact(text: "صاحبي رئيس مركز الإنتاج الإعلامي في مدينة الشارقة للخدمات الإنسانية، ضمن قسم الاتصال المؤسسي"), Fact(text: "صاحبي يعمل في التصوير والمونتاج والتصميم والتغطيات الإعلامية")]
            if let u = Bundle.main.url(forResource: "madina", withExtension: "md"), let t = try? String(contentsOf: u, encoding: .utf8) { m.docs = [Doc(name: "مرجع المدينة", text: t)] }
        }
        return m
    }

    func note(_ s: String) {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "MM-dd HH:mm:ss"
        log.append(f.string(from: Date()) + " " + s); if log.count > 120 { log.removeFirst(20) }
    }

    // MARK: الحفظ
    private var pending: Task<Void, Never>?
    private func saveMind() {
        guard ready else { return }
        pending?.cancel()
        let m = mind, f = mindFile
        pending = Task.detached(priority: .utility) {
            try? await Task.sleep(for: .milliseconds(350)); if Task.isCancelled { return }
            AppModel.write(m, f)
        }
        vaultSoon()
    }
    /// آخر حفظ في خزنة الآيفون، وآخر نسخة خرجت من الجهاز
    @Published var vaultAt = UserDefaults.standard.object(forKey: "vaultAt") as? Date
    @Published var outAt = UserDefaults.standard.object(forKey: "outAt") as? Date
    /// رجعت الذاكرة من الخزنة عند أول تشغيل بعد التثبيت
    private(set) var back = false
    private var vaulting: Task<Void, Never>?
    private func vaultSoon() {
        vaulting?.cancel()
        vaulting = Task { try? await Task.sleep(for: .seconds(6)); if !Task.isCancelled { vault() } }
    }
    private func vault(then: (@MainActor () -> Void)? = nil) {
        vaulting?.cancel(); vaulting = nil
        Vault.save(Snapshot(mind: mind, chats: chats)) { ok, whole in Task { @MainActor in
            if ok { self.vaultAt = Date(); UserDefaults.standard.set(self.vaultAt, forKey: "vaultAt"); if !whole { self.note("الخزنة: النسخة أكبر من الحد، حُفظ الأهم") } } else { self.note("تعذر الحفظ في الخزنة") }
            then?()
        } }
    }
    func wentOut() { outAt = Date(); UserDefaults.standard.set(outAt, forKey: "outAt"); toast = "حُفظت النسخة خارج التطبيق" }
    /// مضى أسبوع على آخر نسخة خارجية وفي الذاكرة ما يستحق
    var due: Bool { mind.facts.count > 5 && Date().timeIntervalSince(outAt ?? .distantPast) > 7 * 86400 }
    nonisolated private static func write(_ m: Mind, _ f: URL) {
        guard let d = try? JSONEncoder().encode(m) else { return }
        try? d.write(to: f, options: .atomic)
    }
    private func saveChat() {
        guard !chat.msgs.isEmpty else { return }
        chat.at = Date()
        if let i = chats.firstIndex(where: { $0.id == chat.id }) { chats.remove(at: i) }
        chats.insert(chat, at: 0)
        keepChat(chat); vaultSoon()
    }
    private func keepChat(_ c: Chat) { if let d = try? JSONEncoder().encode(c) { try? d.write(to: chatDir.appendingPathComponent(c.id.uuidString + ".json"), options: .atomic) } }
    func delete(_ c: Chat) {
        chats.removeAll { $0.id == c.id }; try? FileManager.default.removeItem(at: chatDir.appendingPathComponent(c.id.uuidString + ".json"))
        if chat.id == c.id { chat = Chat() }
    }
    func newChat() { guard !busy else { return }; settle(chat); chat = Chat(); web = false }
    func show(_ c: Chat) { guard !busy else { toast = "انتظر حتى يكتمل الجواب"; return }; if c.id != chat.id { settle(chat); chat = c } }

    // MARK: المرجع بين المحادثات
    /// خلاصة صغيرة تُكتب في الخلفية عند ترك المحادثة، وتبقى ولو حُذفت
    private var settling: Task<Void, Never>?
    private func settle(_ c: Chat, then: (@MainActor () -> Void)? = nil) {
        guard brain == .ready, !busy, settling == nil, c.msgs.count >= 2, (c.settled ?? 0) < c.msgs.count, c.msgs.contains(where: { !$0.mine && !$0.text.isEmpty }) else { then?(); return }
        engine.stop.on = false
        settling = Task {
            let d = await Talk(engine: engine).settle(c)
            settling = nil
            if let d, !engine.stop.on {
                mind.digests.removeAll { $0.chat == c.id && $0.kind == .chat }; mind.digests.append(d); trim()
                if let i = chats.firstIndex(where: { $0.id == c.id }) { chats[i].settled = c.msgs.count; chats[i].title = d.title; keepChat(chats[i]); if chat.id == c.id { chat.settled = c.msgs.count; chat.title = d.title } }
            }
            then?()
        }
    }
    private func trim() { // الأقدم من بحوث الويب يسقط أولاً
        let web = mind.digests.filter { $0.kind == .web }.sorted { $0.at < $1.at }
        if web.count > 300 { let old = Set(web.prefix(web.count - 300).map(\.id)); mind.digests.removeAll { old.contains($0.id) } }
    }
    /// حذف المحادثة مع إبقاء خلاصتها مرجعاً
    func deleteKeeping(_ c: Chat) {
        if mind.digests.contains(where: { $0.chat == c.id }) && (c.settled ?? 0) >= c.msgs.count { delete(c); return }
        toast = "أكتب خلاصتها ثم أحذفها"; settle(c) { self.delete(c) }
    }
    func openChat(_ id: String) {
        if let u = UUID(uuidString: id), let c = chats.first(where: { $0.id == u }) { show(c) }
        else if let u = UUID(uuidString: id), let d = mind.digests.first(where: { $0.chat == u }) { toast = "المحادثة محذوفة، وخلاصتها: \(d.text.prefix(160))" }
    }

    // MARK: المتابعات
    func toggle(_ t: Todo) { if let i = mind.todos.firstIndex(where: { $0.id == t.id }) { mind.todos[i].done.toggle(); mind.todos[i].at = Date() } }
    /// يستخرج المتابعات من رسالة ويسجلها
    func track(_ m: Msg) {
        guard !busy, brain == .ready, let i = chat.msgs.firstIndex(where: { $0.id == m.id }) else { return }
        let before = chat.msgs[..<i].last { $0.mine }?.text ?? "", text = Ask.email(before) ? before : before + "\n\n" + m.text
        busy = true; engine.stop.on = false; status = "يستخرج المتابعات…"
        Task {
            let id = chat.id, l = await Talk(engine: engine).todos(text)
            busy = false; status = ""
            guard !l.isEmpty else { toast = "لم أجد مهمة واضحة"; return }
            save(l, in: id)
            if chat.id == id, let k = chat.msgs.firstIndex(where: { $0.id == m.id }) { chat.msgs[k].todos = l.map(\.id); saveChat() }
        }
    }
    private func save(_ l: [Todo], in id: UUID) {
        mind.todos += l.map { var t = $0; t.chat = id; return t }
        if l.contains(where: { $0.due != nil }) { Remind.ask() }
        toast = l.count == 1 ? "سجلت المتابعة" : "سجلت \(l.count) متابعات"
    }
    /// يخرج الرد ملفاً
    func export(_ m: Msg, _ k: Ask.File) -> URL? {
        // ملاحظات المراجعة له هو، لا تدخل الملف
        let body = m.text.components(separatedBy: "\n").filter { !$0.contains(Ask.review) }.joined(separator: "\n")
        let t = Office.title(Block.parse(body), chat.title.isEmpty ? "مستند" : chat.title)
        let name = String(t.components(separatedBy: CharacterSet(charactersIn: "/\\:*?\"<>|\n#&'")).joined(separator: " ").prefix(50)).trimmingCharacters(in: .whitespaces)
        let u = FileManager.default.temporaryDirectory.appendingPathComponent((name.isEmpty ? "مستند" : name) + (k == .word ? ".docx" : k == .slides ? ".pptx" : ".pdf"))
        let d = k == .word ? Office.word(body) : k == .slides ? Office.powerpoint(body) : Printer.pdf(Office.html(body))
        do { try d.write(to: u, options: .atomic); return u } catch { toast = "تعذر إنشاء الملف"; return nil }
    }

    // MARK: العقل
    func loadBrain() {
        let name = mind.prefs.model
        guard !name.isEmpty, Downloads.shared.has(name) else { brain = .none; return }
        guard loaded != name || brain != .ready, brain != .loading else { return }
        brain = .loading
        let path = Downloads.shared.url(name).path, ram = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824
        #if targetEnvironment(simulator)
        let gpu = false
        #else
        let gpu = true
        #endif
        let size = ((try? FileManager.default.attributesOfItem(atPath: path)[.size]) as? Int) ?? 0
        let ctx = ram > 10 ? 8192 : (size < 3_000_000_000 ? 6144 : 4096)
        Task {
            let t = Date()
            do {
                try await engine.load(path, context: ctx, gpu: gpu)
                loaded = name; brain = .ready; note("حُمّل \(name) في \(Int(Date().timeIntervalSince(t)))ث، السعة \(engine.limit)، الجهاز \(String(format: "%.1f", ram))، المتاح \(os_proc_available_memory() / 1_048_576)")
                if mind.prefs.model != name { loadBrain() }
            } catch { brain = .failed(error.localizedDescription); loaded = ""; note("فشل \(name): \(error.localizedDescription)\n\(Engine.errors)") }
        }
    }
    func use(_ name: String) { guard !busy else { toast = "انتظر حتى يكتمل الجواب"; return }; mind.prefs.model = name; loadBrain() }
    func removeBrain(_ name: String) {
        guard !busy else { toast = "انتظر حتى يكتمل الجواب"; return }
        Task {
            if loaded == name { await engine.unload(); loaded = ""; brain = .none }
            Downloads.shared.remove(name)
            if mind.prefs.model == name { mind.prefs.model = Downloads.shared.files.first ?? ""; loadBrain() }
        }
    }

    private var hold = UIBackgroundTaskIdentifier.invalid
    /// النظام يمنع معالج الرسوم في الخلفية: نوقف الكتابة ونحفظ ما كُتب
    func rest() {
        pending?.cancel(); Self.write(mind, mindFile)
        release(); hold = UIApplication.shared.beginBackgroundTask { [weak self] in self?.release() }
        if busy { engine.stop.on = true }
        vault { if !self.busy { self.release() } }
    }
    private func release() { if hold != .invalid { UIApplication.shared.endBackgroundTask(hold); hold = .invalid } }
    func wake() { outAt = UserDefaults.standard.object(forKey: "outAt") as? Date; if case .failed = brain { loadBrain() } }

    // MARK: المحادثة
    func send(_ text: String) {
        let q = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, !busy else { return }
        var m = Msg(mine: true, text: q)
        if let r = Ask.remember(q) { m.learned = add(Fact(text: r)); m.learnedText = r }
        else if let f = Ask.fix(q), chat.msgs.contains(where: { !$0.mine }) {
            m.learned = add(Fact(kind: .fix, text: f, about: chat.msgs.last { $0.mine }?.text ?? "")); m.learnedText = f
        }
        chat.msgs.append(m)
        if chat.title.isEmpty { chat.title = String(q.replacingOccurrences(of: "\n", with: " ").prefix(48)) }
        saveChat()
        if strong || Ask.strong(q) { strong = false; web = false; askStrong(); return }
        if Ask.remind(q), brain == .ready { remind(q); return }
        reply(web: web || Ask.wantsWeb(q) ? .force : net); web = false
    }
    private var net: Talk.Net { mind.prefs.autoWeb ? .auto : .off }
    /// «ذكرني ...»: يسجل ويؤكد الموعد كما فهمه
    private func remind(_ q: String) {
        busy = true; status = "يسجل التذكير…"; let id = chat.id
        Task {
            await settling?.value
            engine.stop.on = false
            let l = await Talk(engine: engine).todos(q); busy = false; status = ""
            guard !l.isEmpty else { reply(web: .off); return }
            save(l, in: id)
            var r = Msg(mine: false, text: "سجلتها:\n" + l.map { "- \($0.text)" + ($0.due == nil ? "، بلا موعد. قل لي متى أو افتحها من المتابعات" : "، \(Ask.when($0))" + ($0.timed ? "" : "، وأنبهك 9 صباحاً")) }.joined(separator: "\n"))
            r.todos = l.map(\.id); if chat.id == id { chat.msgs.append(r); saveChat() }
        }
    }
    @discardableResult func add(_ f: Fact) -> UUID {
        if let i = mind.facts.firstIndex(where: { $0.kind == f.kind && $0.text == f.text }) { return mind.facts[i].id }
        mind.facts.append(f); return f.id
    }
    /// تصحيح من زر الرسالة: يُحفظ ويعاد الجواب
    func fix(_ m: Msg, _ right: String) {
        guard let i = chat.msgs.firstIndex(where: { $0.id == m.id }), !busy else { return }
        add(Fact(kind: .fix, text: right, about: chat.msgs[..<i].last { $0.mine }?.text ?? ""))
        toast = "حفظت التصحيح"; redo(m)
    }
    func redo(_ m: Msg) {
        guard !busy, let i = chat.msgs.firstIndex(where: { $0.id == m.id }) else { return }
        if m.by != nil { chat.msgs.removeSubrange(i...); askStrong(); return }
        let had = m.sources.contains { $0.url.hasPrefix("http") }
        chat.msgs.removeSubrange(i...); reply(web: had ? .force : net)
    }
    func more(_ m: Msg) {
        guard !busy, chat.msgs.last?.id == m.id else { return }
        chat.msgs.removeLast(); reply(web: .off, continuing: m)
    }
    func halt() { engine.stop.on = true; far?.cancel(); status = "يتوقف…" }

    /// سؤاله الذي جاء هذا الرد عليه
    func question(_ m: Msg) -> String {
        let i = chat.msgs.firstIndex { $0.id == m.id } ?? chat.msgs.count
        return String((chat.msgs[..<i].last { $0.mine }?.text ?? "").prefix(1800))
    }
    /// يعيد السؤال نفسه عند ذكاء أقوى، ويبقى الجواب الأول للمقارنة
    func stronger(_ m: Msg, _ id: String? = nil) {
        guard !busy, let i = chat.msgs.firstIndex(where: { $0.id == m.id }) else { return }
        askStrong(upTo: i, first: id)
    }
    /// يرسل أسئلة هذه المحادثة وأجوبتها فقط. لا ذاكرة ولا ملفات ولا ما أُضيف للسؤال منها
    private func askStrong(upTo: Int? = nil, first: String? = nil) {
        guard !Friends.active.isEmpty else { toast = "اربط ذكاءً واحداً من تبويب العقل، وبعدها اسأل الأقوى"; tab = 4; return }
        var msgs = Array(chat.msgs[..<(upTo ?? chat.msgs.count)]); let id = chat.id
        guard let n = msgs.lastIndex(where: { $0.mine }) else { return }
        msgs = Array(msgs[...n])
        var turns: [(Bool, String)] = [], size = 0
        for m in msgs.reversed() where !m.text.isEmpty {
            // جواب مبني على ذاكرته أو ملفاته لا يخرج
            if !m.mine, m.sources.contains(where: { !$0.url.hasPrefix("http") && !$0.url.hasPrefix("ai:") }) { continue }
            if size + m.text.count > 24_000, !turns.isEmpty { break }
            turns.insert((m.mine, m.text), at: 0); size += m.text.count
        }
        while let f = turns.first, !f.0 { turns.removeFirst() }
        let q = msgs[n].text
        busy = true; live = nil; status = "يسأل الأقوى…"; UIApplication.shared.isIdleTimerDisabled = true
        far = Task {
            defer { busy = false; status = ""; far = nil; UIApplication.shared.isIdleTimerDisabled = false }
            do {
                let (f, t, log) = try await Friends.strong(turns, first: first) { s in Task { @MainActor in if self.busy { self.status = "يسأل \(s)…" } } }
                if !log.isEmpty { note(log) }
                var r = Msg(mine: false, text: Arabic.clean(t)); r.by = f.name
                guard chat.id == id else { return }
                chat.msgs.append(r); saveChat()
                // يبقى الجواب معرفة عنده، منسوباً لصاحبه
                if q.count < 400, t.count > 30, !Ask.unsure(t) { mind.digests.append(Digest(kind: .web, title: String(Ask.bare(q).prefix(90)), text: String(t.prefix(900)) + "\nالمصدر: رأي \(f.name)", keys: [], chat: nil)); trim() }
            } catch {
                if Task.isCancelled || (error as? URLError)?.code == .cancelled { toast = "أوقفت السؤال"; return }
                note("الأقوى: \(error.localizedDescription)"); guard chat.id == id else { return }
                var r = Msg(mine: false, text: "ما وصلني جواب من الذكاء الأقوى.\n\n\(error.localizedDescription)\n\nاضغط «أعد الجواب» للمحاولة، أو أرسل السؤال من جديد لأجيبك أنا."); r.by = ""
                chat.msgs.append(r); saveChat()
            }
        }
    }

    private func reply(web: Talk.Net, continuing: Msg? = nil) {
        guard brain == .ready else { toast = brain == .loading ? "العقل يستعد، لحظات" : "ثبّت عقلاً أولاً من تبويب العقل"; if let c = continuing { chat.msgs.append(c) }; return }
        busy = true; live = nil; status = "يقرأ…"
        if settling != nil { engine.stop.on = true }
        UIApplication.shared.isIdleTimerDisabled = true
        let talk = Talk(engine: engine), id = chat.id
        var c = chat; let think = self.think, m = mind, past = chats
        Task {
            await settling?.value
            engine.stop.on = false
            defer { busy = false; live = nil; status = ""; UIApplication.shared.isIdleTimerDisabled = false; release() }
            let show: @Sendable (String, String, Bool) -> Void = { thought, text, thinking in
                Task { @MainActor in
                    guard self.busy else { return }
                    var l = self.live ?? continuing ?? Msg(mine: false, text: ""); l.text = text; l.thought = thought; self.live = l
                    if !text.isEmpty || thinking, !self.status.hasPrefix("الجزء") { self.status = thinking ? "يفكر…" : "يكتب…" }
                }
            }
            do {
                var r: Msg
                if let x = continuing {
                    r = try await talk.answer(c, mind: m, think: false, prefill: x.text, each: show).0; r.sources = x.sources; r.skill = x.skill
                } else {
                    let a = try await talk.respond(c, mind: m, past: past, web: web, think: think, step: { s in Task { @MainActor in self.step(s) } }, each: show)
                    r = a.msg; c.msgs[c.msgs.count - 1].extra = a.plan.extra
                    if !a.plan.log.isEmpty { note(a.plan.log) }
                    for (k, v) in a.plan.notes { if let i = mind.docs.firstIndex(where: { $0.id == k }) { mind.docs[i].notes = v } }
                    if r.text.isEmpty, !r.cut { r.text = "تعذر علي الجواب هذه المرة. اضغط «أعد الجواب»."; note("جواب فارغ: \(a.out.tokens) \(a.out.raw.prefix(200))") }
                    // ما تحقق منه من الإنترنت يبقى معرفة عنده
                    if a.plan.searched != nil, !r.cut, r.text.count > 30, !Ask.unsure(r.text), let q = c.msgs.last?.text {
                        let src = a.plan.sources.filter { $0.url.hasPrefix("http") }.prefix(2).map(\.title).joined(separator: "، ")
                        mind.digests.append(Digest(kind: .web, title: String(Ask.bare(q).prefix(90)), text: String(r.text.prefix(700)) + "\nالمصدر: " + src, keys: [a.plan.searched!], chat: nil)); trim()
                    }
                }
                guard chat.id == id else { return }
                c.msgs.append(r); chat = c; live = nil; saveChat()
                if mind.prefs.autoLearn, !r.cut, continuing == nil, c.msgs.dropLast().last?.learned == nil {
                    status = "يراجع ما قلته…"
                    let l = await talk.learn(c, mind: m)
                    if !l.isEmpty, !engine.stop.on, let i = chat.msgs.indices.last {
                        let ids = l.map { add(Fact(text: $0, auto: true)) }
                        chat.msgs[i].learned = ids[0]; chat.msgs[i].learnedMore = Array(ids.dropFirst()); chat.msgs[i].learnedText = l.joined(separator: "\n"); saveChat()
                    }
                }
            } catch {
                note("خطأ: \(error.localizedDescription)\n\(Engine.errors)")
                var r = live ?? Msg(mine: false, text: ""); r.cut = true
                if let x = continuing, r.text.isEmpty { r = x }
                chat.msgs.append(r); saveChat()
                if UIApplication.shared.applicationState != .background { toast = error.localizedDescription }
            }
        }
    }
    private func step(_ s: Talk.Step) {
        guard busy else { return }
        switch s {
        case .searching(let q): live = nil; status = q.isEmpty ? "بيدور…" : "بيدور… \(q)"
        case .reading(let n): status = n == 0 ? "لم تصل نتائج" : "يقرأ \(n) من النتائج…"
        case .part(let i, let n, let d): status = "الجزء \(i) من \(n) في «\(d)»"
        case .asking(let n): status = n == 1 ? "بيدور… ويستشير ذكاءً آخر" : "بيدور… ويستشير \(n) ذكاءات…"
        case .writing: status = think ? "يفكر…" : "يقرأ…"
        }
    }
    func forget(_ m: Msg) {
        let ids = [m.learned].compactMap { $0 } + (m.learnedMore ?? []); mind.facts.removeAll { ids.contains($0.id) }
        if let i = chat.msgs.firstIndex(where: { $0.id == m.id }) { chat.msgs[i].learned = nil; chat.msgs[i].learnedText = nil; saveChat() }
    }

    // MARK: الملفات والمهارات
    /// ملف فُتح بالتطبيق من أي مكان: نسخة ذاكرة، مهارة، أو معلومات
    func open(_ u: URL) {
        let got = u.startAccessingSecurityScopedResource(); defer { if got { u.stopAccessingSecurityScopedResource() } }
        let ext = u.pathExtension.lowercased()
        if ext == "gguf" { Downloads.shared.adopt(u); return }
        guard let d = try? Data(contentsOf: u) else { toast = "تعذر فتح الملف"; return }
        if ["json", "aqli"].contains(ext), let s = Snapshot.read(d) { merge(s); return }
        if ["skill", "zip"].contains(ext) || (ext == "md" && String(decoding: d.prefix(4), as: UTF8.self).hasPrefix("---")) { teach(d, u.lastPathComponent); tab = 3; return }
        keep(u, d) { _ in self.tab = 2 }
    }
    func teach(_ k: Skill) { if let i = mind.skills.firstIndex(where: { $0.id == k.id }) { mind.skills[i] = k } else { mind.skills.insert(k, at: 0) }; toast = "تعلمت مهارة «\(k.name)»" }
    func teach(_ d: Data, _ name: String) {
        let s = SkillFile.load(d, file: name)
        guard !s.isEmpty else { toast = "لم أجد مهارة في هذا الملف"; return }
        for k in s { if let i = mind.skills.firstIndex(where: { $0.id == k.id }) { mind.skills[i] = k } else { mind.skills.insert(k, at: 0) } }
        toast = s.count == 1 ? "تعلمت مهارة «\(s[0].name)»" : "تعلمت \(s.count) مهارات"
    }
    func drop(_ s: Skill) {
        if s.id.hasPrefix("base.") { UserDefaults.standard.set((UserDefaults.standard.stringArray(forKey: "gone") ?? []) + [s.id], forKey: "gone") }
        mind.skills.removeAll { $0.id == s.id }; if chat.skill == s.id { chat.skill = nil }
    }
    func merge(_ s: Snapshot) {
        var n = mind.merge(s.mind)
        for c in s.chats where !chats.contains(where: { $0.id == c.id }) { chats.append(c); keepChat(c); n += 1 }
        chats.sort { $0.at > $1.at }; mind.prefs.welcomed = true; vaultSoon()
        toast = n == 0 ? "كل ما في النسخة موجود عندي" : "رجعت ذاكرتي: \(mind.facts.count) معلومة و\(mind.docs.count) ملف و\(chats.count) محادثة"
    }
    /// يقرأ الملف ويحفظ نصه في الذاكرة
    func keep(_ u: URL, _ d: Data, done: @escaping @MainActor (Doc) -> Void) {
        let name = u.deletingPathExtension().lastPathComponent, ext = u.pathExtension.lowercased()
        toast = "أقرأ الملف…"
        Task {
            let t = Arabic.digits(await Reader.text(d, ext)).trimmingCharacters(in: .whitespacesAndNewlines)
            guard t.count > 2 else { toast = "لم أجد نصاً في هذا الملف"; return }
            let doc = Doc(name: name, text: String(t.prefix(600_000)))
            mind.docs.removeAll { $0.name == name && $0.text == doc.text }
            mind.docs.insert(doc, at: 0); toast = "حفظت «\(name)»"; done(doc)
        }
    }
    func backup() -> URL? { Self.file(Snapshot(mind: mind, chats: chats)) }
    nonisolated static func file(_ s: Snapshot) -> URL? {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.calendar = Calendar(identifier: .gregorian); f.dateFormat = "yyyy-MM-dd"
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("مخ عقلي \(f.string(from: Date())).json")
        guard let d = s.data, (try? d.write(to: u, options: .atomic)) != nil else { return nil }
        return u
    }
    /// يقرأ من الملفات مباشرة بلا تحميل العقل، للاختصارات
    nonisolated static func fromDisk() -> URL? {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Aqli")
        guard let d = try? Data(contentsOf: root.appendingPathComponent("mind.json")), let m = try? JSONDecoder().decode(Mind.self, from: d) else { return nil }
        let c = ((try? FileManager.default.contentsOfDirectory(at: root.appendingPathComponent("chats"), includingPropertiesForKeys: nil)) ?? []).compactMap { try? JSONDecoder().decode(Chat.self, from: Data(contentsOf: $0)) }
        return file(Snapshot(mind: m, chats: c))
    }
    var report: String {
        "عقلي \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] ?? "")\nالعقل: \(mind.prefs.model) \(brain)\nالذاكرة: \(mind.facts.count) معلومة، \(mind.docs.count) ملف، \(mind.skills.count) مهارة، \(mind.digests.count) خلاصة، \(mind.todos.count) متابعة\nالمتاح: \(os_proc_available_memory() / 1_048_576)\nآخر تجمد: \(UserDefaults.standard.string(forKey: "lastHang") ?? "لا يوجد")\nآخر عطل: \(UserDefaults.standard.string(forKey: "lastCrash") ?? "لا يوجد")\n\n" + log.joined(separator: "\n") + "\n" + Engine.errors
    }
}
