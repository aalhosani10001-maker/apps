import SwiftUI
import UIKit

@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()
    enum Brain: Equatable { case none, loading, ready, failed(String) }

    @Published var mind = Mind() { didSet { saveMind() } }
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
        if m == nil, let c = Vault.load(), let v = try? JSONDecoder().decode(Mind.self, from: c) { m = v; m?.prefs.model = ""; note("استُرجعت الذاكرة من خزنة الآيفون") }
        mind = Self.fresh(m ?? Mind(), first: m == nil)
        ready = true
        for f in (try? FileManager.default.contentsOfDirectory(at: chatDir, includingPropertiesForKeys: nil)) ?? [] {
            if let d = try? Data(contentsOf: f), let c = try? JSONDecoder().decode(Chat.self, from: d) { chats.append(c) }
        }
        chats.sort { $0.at > $1.at }
        if let c = chats.first, Date().timeIntervalSince(c.at) < 6 * 3600 { chat = c }
        if let i = Self.args.firstIndex(of: "-tab"), Self.args.indices.contains(i + 1) { tab = Int(Self.args[i + 1]) ?? 0 }
        #if DEBUG
        if Self.args.contains("-demo") { Demo.fill(self) }
        #endif
        if mind.prefs.model.isEmpty || !Downloads.shared.has(mind.prefs.model) { mind.prefs.model = Downloads.shared.files.first ?? "" }
        Watch.start()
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
    }
    nonisolated private static func write(_ m: Mind, _ f: URL) {
        guard let d = try? JSONEncoder().encode(m) else { return }
        try? d.write(to: f, options: .atomic)
        var small = m; small.docs = m.docs.filter { $0.text.count < 20000 }
        if let s = try? JSONEncoder().encode(small), s.count < 900_000 { Vault.save(s) }
    }
    private func saveChat() {
        guard !chat.msgs.isEmpty else { return }
        chat.at = Date()
        if let i = chats.firstIndex(where: { $0.id == chat.id }) { chats.remove(at: i) }
        chats.insert(chat, at: 0)
        if let d = try? JSONEncoder().encode(chat) { try? d.write(to: chatDir.appendingPathComponent(chat.id.uuidString + ".json"), options: .atomic) }
    }
    func delete(_ c: Chat) {
        chats.removeAll { $0.id == c.id }; try? FileManager.default.removeItem(at: chatDir.appendingPathComponent(c.id.uuidString + ".json"))
        if chat.id == c.id { chat = Chat() }
    }
    func newChat() { guard !busy else { return }; chat = Chat(); web = false }
    func show(_ c: Chat) { guard !busy else { toast = "انتظر حتى يكتمل الجواب"; return }; chat = c }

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
        guard busy else { return }
        hold = UIApplication.shared.beginBackgroundTask { [weak self] in self?.release() }
        engine.stop.on = true
    }
    private func release() { if hold != .invalid { UIApplication.shared.endBackgroundTask(hold); hold = .invalid } }
    func wake() { if case .failed = brain { loadBrain() } }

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
        saveChat(); reply(web: web || Ask.wantsWeb(q)); web = false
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
        let had = m.sources.contains { !$0.url.isEmpty }
        chat.msgs.removeSubrange(i...); reply(web: had)
    }
    func more(_ m: Msg) {
        guard !busy, chat.msgs.last?.id == m.id else { return }
        chat.msgs.removeLast(); reply(web: false, continuing: m)
    }
    func halt() { engine.stop.on = true; status = "يتوقف…" }

    private func reply(web: Bool, continuing: Msg? = nil) {
        guard brain == .ready else { toast = brain == .loading ? "العقل يستعد، لحظات" : "ثبّت عقلاً أولاً من تبويب العقل"; if let c = continuing { chat.msgs.append(c) }; return }
        busy = true; live = nil; status = web ? "يجهز البحث…" : "يقرأ…"; engine.stop.on = false
        UIApplication.shared.isIdleTimerDisabled = true
        let talk = Talk(engine: engine), id = chat.id
        var c = chat; let think = self.think, m = mind
        Task {
            defer { busy = false; live = nil; status = ""; UIApplication.shared.isIdleTimerDisabled = false; release() }
            do {
                var plan = Talk.Plan()
                if continuing == nil {
                    plan = await talk.plan(c, mind: m, web: web) { s in Task { @MainActor in self.step(s) } }
                    if engine.stop.on { chat.msgs.append(Msg(mine: false, text: "", cut: true)); saveChat(); return }
                    c.msgs[c.msgs.count - 1].extra = plan.extra
                    if !plan.log.isEmpty { note(plan.log) }
                }
                status = think ? "يفكر…" : "يقرأ…"
                let seed = Msg(mine: false, text: continuing?.text ?? "", sources: continuing?.sources ?? plan.sources, skill: continuing?.skill ?? plan.skill?.name)
                var (r, o) = try await talk.answer(c, mind: m, think: think && continuing == nil, prefill: continuing?.text ?? "") { thought, text, busy in
                    Task { @MainActor in
                        guard self.busy else { return }
                        var l = self.live ?? seed; l.text = text; l.thought = thought; self.live = l
                        self.status = busy ? "يفكر…" : "يكتب…"
                    }
                }
                r.sources = seed.sources; r.skill = seed.skill
                if r.text.isEmpty, !o.stopped { r.text = "ما طلع مني جواب. جرب تعيد صياغة السؤال."; note("جواب فارغ: \(o.tokens) \(o.raw.prefix(200))") }
                guard chat.id == id else { return }
                c.msgs.append(r); chat = c; live = nil; saveChat()
                if mind.prefs.autoLearn, !r.cut, continuing == nil, c.msgs.dropLast().last?.learned == nil {
                    status = "يراجع ما قلته…"
                    if let t = await talk.learn(c, mind: m), !engine.stop.on, let i = chat.msgs.indices.last {
                        chat.msgs[i].learned = add(Fact(text: t, auto: true)); chat.msgs[i].learnedText = t; saveChat()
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
        switch s {
        case .searching(let q): status = q.isEmpty ? "يكتب عبارة البحث…" : "يبحث عن: \(q)"
        case .reading(let n): status = n == 0 ? "لم تصل نتائج" : "يقرأ \(n) من النتائج…"
        default: break
        }
    }
    func forget(_ m: Msg) {
        if let id = m.learned { mind.facts.removeAll { $0.id == id } }
        if let i = chat.msgs.firstIndex(where: { $0.id == m.id }) { chat.msgs[i].learned = nil; chat.msgs[i].learnedText = nil; saveChat() }
    }

    // MARK: الملفات والمهارات
    /// ملف فُتح بالتطبيق من أي مكان: نسخة ذاكرة، مهارة، أو معلومات
    func open(_ u: URL) {
        let got = u.startAccessingSecurityScopedResource(); defer { if got { u.stopAccessingSecurityScopedResource() } }
        let ext = u.pathExtension.lowercased()
        if ext == "gguf" { Downloads.shared.adopt(u); return }
        guard let d = try? Data(contentsOf: u) else { toast = "تعذر فتح الملف"; return }
        if ext == "json", let m = try? JSONDecoder().decode(Mind.self, from: d) { merge(m); return }
        if ["skill", "zip"].contains(ext) || (ext == "md" && String(decoding: d.prefix(4), as: UTF8.self).hasPrefix("---")) { teach(d, u.lastPathComponent); tab = 2; return }
        keep(u, d) { _ in self.tab = 1 }
    }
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
    func merge(_ m: Mind) {
        var n = 0
        for f in m.facts where !mind.facts.contains(where: { $0.text == f.text }) { mind.facts.append(f); n += 1 }
        for d in m.docs where !mind.docs.contains(where: { $0.name == d.name && $0.text == d.text }) { mind.docs.append(d); n += 1 }
        for s in m.skills where !mind.skills.contains(where: { $0.id == s.id }) { mind.skills.append(s); n += 1 }
        if mind.prefs.tone.isEmpty { mind.prefs.tone = m.prefs.tone }
        toast = n == 0 ? "كل ما في النسخة موجود عندي" : "أضفت \(n) من النسخة"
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
    func backup() -> URL? {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.calendar = Calendar(identifier: .gregorian); f.dateFormat = "yyyy-MM-dd"
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("ذاكرة عقلي \(f.string(from: Date())).json")
        guard let d = try? JSONEncoder().encode(mind), (try? d.write(to: u)) != nil else { return nil }
        return u
    }
    var report: String {
        "عقلي \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] ?? "")\nالعقل: \(mind.prefs.model) \(brain)\nالذاكرة: \(mind.facts.count) معلومة، \(mind.docs.count) ملف، \(mind.skills.count) مهارة\nالمتاح: \(os_proc_available_memory() / 1_048_576)\nآخر تجمد: \(UserDefaults.standard.string(forKey: "lastHang") ?? "لا يوجد")\nآخر عطل: \(UserDefaults.standard.string(forKey: "lastCrash") ?? "لا يوجد")\n\n" + log.joined(separator: "\n") + "\n" + Engine.errors
    }
}
