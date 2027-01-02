import SwiftUI
import PDFKit
import Vision
import WebKit
import AVFoundation
import Security
import UniformTypeIdentifiers

/// قراءة نص أي ملف داخل الجهاز
enum Reader {
    static func text(_ d: Data, _ ext: String) async -> String {
        await Task.detached(priority: .userInitiated) { () -> String in
            if ext == "pdf" || d.prefix(5) == Data("%PDF-".utf8) {
                guard let p = PDFDocument(data: d) else { return "" }
                let t = (0..<p.pageCount).compactMap { p.page(at: $0)?.string }.joined(separator: "\n\n")
                // بعض الملفات العربية تُخرج حروفاً مشوهة أو صوراً بلا نص: نقرأها بالنظر
                let odd = t.unicodeScalars.filter { (0xFB50...0xFEFC).contains($0.value) || $0.value == 0xFFFD }.count
                if t.count > 40 * max(1, p.pageCount), odd < t.count / 10 { return t }
                let seen = (0..<min(40, p.pageCount)).compactMap { i in p.page(at: i).map { see($0.thumbnail(of: CGSize(width: 1700, height: 2200), for: .mediaBox)) } }.joined(separator: "\n\n")
                return seen.count > 20 ? seen : t.precomposedStringWithCompatibilityMapping
            }
            if ext == "docx" { return Zip.word(d) ?? "" }
            if ext == "pptx" { return Office.readSlides(d) ?? "" }
            if ext == "xlsx" { return Office.readSheet(d) ?? "" }
            if let i = UIImage(data: d) { return see(i) }
            if ["rtf", "html", "htm"].contains(ext) {
                if ext == "rtf" { return (try? NSAttributedString(data: d, options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil))?.string ?? "" }
                return Web.page(String(decoding: d, as: UTF8.self))
            }
            if d.prefix(4) == Data([0x50, 0x4B, 3, 4]) { return Zip.word(d) ?? Office.readSlides(d) ?? Office.readSheet(d) ?? "" }
            if let s = String(data: d, encoding: .utf8) ?? String(data: d, encoding: .utf16) { return s }
            let arabic = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.windowsArabic.rawValue)))
            return d.contains(0) ? "" : String(data: d, encoding: arabic) ?? ""
        }.value
    }
    static func see(_ i: UIImage) -> String {
        guard let c = i.cgImage else { return "" }
        let r = VNRecognizeTextRequest(); r.recognitionLevel = .accurate; r.usesLanguageCorrection = true
        let can = (try? r.supportedRecognitionLanguages()) ?? []
        r.recognitionLanguages = ["ar-SA", "ars-SA", "en-US"].filter(can.contains)
        let o: CGImagePropertyOrientation = [.up: .up, .down: .down, .left: .left, .right: .right][i.imageOrientation] ?? .up
        try? VNImageRequestHandler(cgImage: c, orientation: o).perform([r])
        return (r.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }
}

/// متصفح مخفي لقراءة صفحات لا تعطي نصها إلا لمتصفح
@MainActor
final class Browser: NSObject, WKNavigationDelegate {
    private static var alive: Set<Browser> = []
    private let v: WKWebView
    private var done: CheckedContinuation<String?, Never>?
    private override init() {
        let c = WKWebViewConfiguration(); c.websiteDataStore = .nonPersistent(); c.mediaTypesRequiringUserActionForPlayback = .all
        v = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 800), configuration: c); super.init(); v.navigationDelegate = self
    }
    static func read(_ s: String) async -> String? {
        guard let u = URL(string: s) else { return nil }
        let b = Browser(); alive.insert(b); defer { alive.remove(b) }
        return await withCheckedContinuation { c in
            b.done = c; b.v.load(URLRequest(url: u, timeoutInterval: 12))
            Task { try? await Task.sleep(for: .seconds(13)); b.grab() }
        }
    }
    private func grab() {
        guard let d = done else { return }; done = nil
        v.evaluateJavaScript("document.documentElement.outerHTML") { r, _ in self.v.stopLoading(); d.resume(returning: r as? String) }
    }
    func webView(_ w: WKWebView, didFinish n: WKNavigation!) {
        Task { try? await Task.sleep(for: .seconds(w.url?.host?.contains("news.google") == true ? 4 : 1)); if w.url?.host?.contains("news.google") != true { self.grab() } }
    }
    func webView(_ w: WKWebView, didFail n: WKNavigation!, withError e: Error) { grab() }
    func webView(_ w: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) { if (e as NSError).code != NSURLErrorCancelled { grab() } }
}

@MainActor
final class Voice: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    static let shared = Voice()
    @Published var reading: UUID?
    private let s = AVSpeechSynthesizer()
    override private init() { super.init(); s.delegate = self }
    func toggle(_ m: Msg) {
        let was = reading; s.stopSpeaking(at: .immediate); reading = nil
        guard was != m.id else { return }
        let clean = m.text.replacingOccurrences(of: "[*#`_>]|\\[\\d+\\]", with: "", options: .regularExpression)
        let u = AVSpeechUtterance(string: clean)
        let latin = clean.unicodeScalars.filter { (0x0600...0x06FF).contains($0.value) }.isEmpty
        u.voice = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix(latin ? "en" : "ar") }.max { $0.quality.rawValue < $1.quality.rawValue }
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: .duckOthers); try? AVAudioSession.sharedInstance().setActive(true)
        reading = m.id; s.speak(u)
    }
    nonisolated func speechSynthesizer(_ x: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) { Task { @MainActor in self.reading = nil } }
}

/// خزنة الآيفون: تبقى بعد حذف التطبيق. النسخة مقسمة لقطع، وتُكتب في مكان ثانٍ ثم يُبدّل المؤشر، فلا يفسد انقطاعٌ النسخة السابقة
enum Vault {
    private static let q = DispatchQueue(label: "vault", qos: .utility)
    private static let piece = 400_000
    private static func key(_ a: String) -> [String: Any] { [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "com.abdelaziz.aqli.vault", kSecAttrAccount as String: a] }
    private static func get(_ a: String) -> Data? {
        var k = key(a); k[kSecReturnData as String] = true; var o: AnyObject?
        return SecItemCopyMatching(k as CFDictionary, &o) == errSecSuccess ? o as? Data : nil
    }
    private static func put(_ a: String, _ d: Data) -> Bool {
        let set: [String: Any] = [kSecValueData as String: d, kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock]
        let r = SecItemUpdate(key(a) as CFDictionary, set as CFDictionary)
        return r == errSecSuccess || (r == errSecItemNotFound && SecItemAdd(key(a).merging(set) { $1 } as CFDictionary, nil) == errSecSuccess)
    }
    private static func del(_ a: String) { SecItemDelete(key(a) as CFDictionary) }
    /// المؤشر: الجهة، عدد القطع، الحجم
    private static func head() -> (String, Int, Int)? {
        guard let h = get("head").map({ String(decoding: $0, as: UTF8.self) })?.split(separator: "|"), h.count == 3, let n = Int(h[1]), let z = Int(h[2]) else { return nil }
        return (String(h[0]), n, z)
    }
    static func load() -> Snapshot? {
        if let (s, n, z) = head() {
            var all = Data(); for i in 0..<n { guard let p = get("\(s)\(i)") else { break }; all += p }
            if all.count == z, let d = try? (all as NSData).decompressed(using: .zlib) as Data, let r = Snapshot.read(d) { return r }
        }
        return get("mind").flatMap { try? ($0 as NSData).decompressed(using: .zlib) as Data }.flatMap(Snapshot.read)
    }
    static func save(_ s: Snapshot, done: @escaping @Sendable (Bool, Bool) -> Void) {
        q.async {
            guard let (raw, whole) = s.fit(12_000_000), let z = try? (raw as NSData).compressed(using: .zlib) as Data else { done(false, false); return }
            let old = head(), side = old?.0 == "a" ? "b" : "a"
            let n = (z.count + piece - 1) / piece
            for i in 0..<n where !put("\(side)\(i)", z.subdata(in: (i * piece)..<min(z.count, (i + 1) * piece))) { done(false, false); return }
            guard put("head", Data("\(side)|\(n)|\(z.count)".utf8)) else { done(false, false); return }
            if let old { for i in 0..<old.1 { del("\(old.0)\(i)") } }
            del("mind"); done(true, whole)
        }
    }
    static func clear() { q.async { SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "com.abdelaziz.aqli.vault"] as CFDictionary) } }
}

/// يراقب تجمد الواجهة ويسجله في سجل التشخيص
enum Watch {
    nonisolated(unsafe) private static var beat = Date()
    nonisolated(unsafe) static var worst = 0.0
    private static let q = DispatchQueue(label: "watch")
    private static let t = DispatchSource.makeTimerSource(queue: q)
    static func start() {
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: nil) { _ in q.async { beat = Date() } }
        t.schedule(deadline: .now() + 2, repeating: 1)
        t.setEventHandler {
            let gap = Date().timeIntervalSince(beat)
            if gap > 4, gap < 60 { worst = max(worst, gap); UserDefaults.standard.set("\(Int(gap)) ثانية، \(Date())", forKey: "lastHang") }
            DispatchQueue.main.async { q.async { beat = Date() } }
        }
        t.resume()
    }
}

/// مفاتيح الذكاءات الأخرى في خزنة الآيفون، منفصلة عن نسخة المخ
enum Keys {
    private static let key: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "com.abdelaziz.aqli.friends", kSecAttrAccount as String: "all"]
    static func load() -> [Friend] {
        var k = key; k[kSecReturnData as String] = true; var o: AnyObject?
        var old: [Friend] = []
        if SecItemCopyMatching(k as CFDictionary, &o) == errSecSuccess, let d = o as? Data { old = (try? JSONDecoder().decode([Friend].self, from: d)) ?? [] }
        // العناوين والأوصاف من النسخة الحالية، والمفتاح والاختيار من المحفوظ
        var all = Friend.known
        for i in all.indices { if let x = old.first(where: { $0.id == all[i].id }) { if all[i].open { all[i].on = x.on; continue }; all[i].key = x.key; all[i].model = x.model; all[i].on = x.on; all[i].best = x.best; all[i].spare = x.spare } }
        return all + old.filter { x in !Friend.known.contains { $0.id == x.id } }
    }
    static func save(_ l: [Friend]) {
        guard let d = try? JSONEncoder().encode(l.filter(\.ready)) else { return }
        let set: [String: Any] = [kSecValueData as String: d, kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        if SecItemUpdate(key as CFDictionary, set as CFDictionary) == errSecItemNotFound { SecItemAdd(key.merging(set) { $1 } as CFDictionary, nil) }
    }
}

extension Keys {
    private static let seek: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "com.abdelaziz.aqli.search", kSecAttrAccount as String: "engine"]
    static func engine() -> Seek.Engine {
        var k = seek; k[kSecReturnData as String] = true; var o: AnyObject?
        guard SecItemCopyMatching(k as CFDictionary, &o) == errSecSuccess, let d = o as? Data, let e = try? JSONDecoder().decode(Seek.Engine.self, from: d) else { return Seek.Engine() }
        return e
    }
    static func save(_ e: Seek.Engine) {
        SecItemDelete(seek as CFDictionary); guard e != Seek.Engine(), let d = try? JSONEncoder().encode(e) else { return }
        SecItemAdd(seek.merging([kSecValueData as String: d, kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]) { $1 } as CFDictionary, nil)
    }
}

/// صفحات للطباعة بمقاس أي فور
enum Printer {
    @MainActor static func pdf(_ html: String) -> Data {
        let r = UIPrintPageRenderer(), page = CGRect(x: 0, y: 0, width: 595, height: 842)
        r.addPrintFormatter(UIMarkupTextPrintFormatter(markupText: html), startingAtPageAt: 0)
        r.setValue(page, forKey: "paperRect"); r.setValue(page.insetBy(dx: 54, dy: 54), forKey: "printableRect")
        let d = NSMutableData(); UIGraphicsBeginPDFContextToData(d, page, nil); r.prepare(forDrawingPages: NSRange(location: 0, length: r.numberOfPages))
        for i in 0..<r.numberOfPages { UIGraphicsBeginPDFPage(); r.drawPage(at: i, in: page) }
        UIGraphicsEndPDFContext(); return d as Data
    }
}

struct ShareItem: Identifiable { let id = UUID(); let value: Any }
struct ShareSheet: UIViewControllerRepresentable {
    let value: Any
    var done: (() -> Void)?
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let c = UIActivityViewController(activityItems: [value], applicationActivities: nil)
        c.completionWithItemsHandler = { _, ok, _, _ in if ok { done?() } }; return c
    }
    func updateUIViewController(_ c: UIActivityViewController, context: Context) {}
}
/// استيراد بالنسخ فقط: الفتح في المكان لا يعمل على جهازه
struct FilePicker: UIViewControllerRepresentable {
    var types: [UTType] = [.item]
    let done: (URL) -> Void
    func makeCoordinator() -> Pick { Pick(done) }
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let c = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true); c.delegate = context.coordinator; return c
    }
    func updateUIViewController(_ c: UIDocumentPickerViewController, context: Context) {}
    final class Pick: NSObject, UIDocumentPickerDelegate {
        let done: (URL) -> Void
        init(_ d: @escaping (URL) -> Void) { done = d }
        func documentPicker(_ c: UIDocumentPickerViewController, didPickDocumentsAt u: [URL]) { if let f = u.first { done(f) } }
    }
}

#if DEBUG
enum Demo {
    /// الخزنة: -vault1 يملأ ويحفظ، ثم يُحذف التطبيق ويُثبت، و-vault2 يتأكد أن كل شيء رجع
    @MainActor static func vault(_ a: AppModel) async {
        func out(_ s: String) { try? s.write(toFile: "/tmp/aqli-vault.txt", atomically: true, encoding: .utf8) }
        if AppModel.args.contains("-vault1") {
            a.add(Fact(text: "علامة الخزنة 77")); a.mind.digests = [Digest(title: "ت", text: "خ")]; a.mind.todos = [Todo(text: "م", due: Date().addingTimeInterval(9000), timed: true)]
            a.mind.docs.append(Doc(name: "ملف كبير", text: (0..<90_000).map { _ in String(Int.random(in: 1000...99999)) }.joined(separator: " ")))
            var c = Chat(); c.title = "محادثة الخزنة"; c.msgs = [Msg(mine: true, text: "مرحبا")]; a.chat = c; a.chats = [c]; a.chat.skill = nil
            for _ in 0..<40 { try? await Task.sleep(for: .seconds(1)); if a.vaultAt != nil { break } }
            try? await Task.sleep(for: .seconds(8))
            out("حُفظ \(a.vaultAt != nil)\n" + a.report)
        } else {
            let big = a.mind.docs.first { $0.name == "ملف كبير" }?.text.count ?? 0
            try? await Task.sleep(for: .seconds(2)) // الحفظ على القرص مؤجل قليلاً
            let f = AppModel.fromDisk().flatMap { try? Data(contentsOf: $0) }.flatMap(Snapshot.read)
            out("رجع \(a.back) علامة \(a.mind.facts.contains { $0.text.contains("77") }) ملف \(big) محادثات \(a.chats.map(\.title)) مهارات \(a.mind.skills.count) خلاصات \(a.mind.digests.count) متابعات \(a.mind.todos.count) اختصار \(f?.mind.facts.count ?? -1)\n" + a.report)
        }
    }
    /// محادثة آلية متكررة بلا أداة اختبار، لكشف تجمد الواجهة
    @MainActor static func auto(_ a: AppModel) async {
        a.mind.prefs.welcomed = true; a.newChat()
        while a.brain != .ready { try? await Task.sleep(for: .seconds(1)) }
        var out = ""
        let one = AppModel.args.contains("-search"), most = one ? 600.0 : 25.0
        let list: [String] = one ? ["ابحث عن سعر الذهب اليوم في الإمارات"] : ["مرحبا", "اكتب فقرة طويلة عن البحر", "تذكر أن القهوة الساعة 5", "غلط، الصحيح الساعة 6", "عندي ولد اسمه سالم", "ابحث عن سعر الذهب اليوم", "اكتب قائمة مدن", "شكرا"]
        for (i, q) in list.enumerated() {
            a.send(q); let t = Date()
            while a.busy, Date().timeIntervalSince(t) < most { try? await Task.sleep(for: .milliseconds(300)) }
            a.halt(); while a.busy { try? await Task.sleep(for: .milliseconds(200)) }
            let l = a.chat.msgs.last
            out += "\(i) \(Int(Date().timeIntervalSince(t)))s مصادر \(l?.sources.count ?? 0) مقطوع \(l?.cut ?? false) تجمد \(Int(Watch.worst)): \((l?.text ?? "").prefix(90).replacingOccurrences(of: "\n", with: " "))\n"
            try? out.write(toFile: "/tmp/aqli-auto.txt", atomically: true, encoding: .utf8)
        }
        try? (out + "اكتمل\n" + a.report).write(toFile: "/tmp/aqli-auto.txt", atomically: true, encoding: .utf8)
    }
    @MainActor static func fill(_ a: AppModel) {
        a.mind.prefs.welcomed = true
        a.mind.facts.append(Fact(text: "اجتماع الفريق كل أحد الساعة 9 صباحاً"))
        a.mind.facts.append(Fact(text: "صاحبي عنده ولد اسمه يوسف يحب السيارات", auto: true))
        a.mind.facts.append(Fact(kind: .fix, text: "مدة ستوري المدينة 15 ثانية وليست 30", about: "اكتب لي ستوري عن شهر التقنيات"))
        var c = Chat(); c.title = "متى تأسس مركز التدخل المبكر"
        var r = Msg(mine: false, text: "تأسس سنة **1992**، وافتتح رسمياً سنة 1994.\n\nيخدم الأطفال من الولادة إلى 5 سنوات وأسرهم، وخدماته:\n- الكشف والتقييم النمائي\n- تدريب الأسرة في بيتها\n- التعليم المبكر والعلاج المساند")
        r.sources = [Source(title: "مرجع المدينة", url: "")]
        var l = Msg(mine: false, text: "ما دام يوسف يحب السيارات فجرب له:\n1. مكعبات تركيب سيارة يبنيها بنفسه\n2. مسار سباق صغير تلعبونه معاً\n\nالأولى أفضل إذا كان يحب الفك والتركيب.")
        l.learned = UUID(); l.learnedText = "صاحبي عنده ولد اسمه يوسف يحب السيارات"
        c.msgs = [Msg(mine: true, text: "متى تأسس مركز التدخل المبكر ومن يخدم؟"), r, Msg(mine: true, text: "عندي ولد اسمه يوسف يحب السيارات، وش هدية تناسبه؟"), l]
        if AppModel.args.contains("-table") {
            let h = [("أوبن شوت", "openshot.org", "مجاني", "محرر فيديو مفتوح بلا علامة مائية"), ("كاب كات", "capcut.com", "مجاني جزئياً", "قوالب جاهزة وترجمة تلقائية"), ("دافينشي", "blackmagicdesign.com", "مجاني جزئياً", "تلوين احترافي، يحتاج جهازاً قوياً")]
            c.msgs = [Msg(mine: true, text: "ابحث لي عن برامج مونتاج"), Msg(mine: false, text: Seek.table(h.enumerated().map { Seek.Row(at: $0.offset, name: $0.element.0, cost: $0.element.2, note: $0.element.3) }, h.map { Web.Hit(title: $0.0, url: "https://" + $0.1, text: "") }))]
        }
        if AppModel.args.contains("-strong") {
            var b = Msg(mine: false, text: "ابدأ بتحديد هدف واحد للحملة، ثم اختر الجمهور والمنصة.\n\n1. الهدف: زيادة الحضور\n2. الجمهور: أولياء الأمور\n3. القياس: عدد المسجلين"); b.by = "ديب سيك"
            c.msgs = [Msg(mine: true, text: "كيف أخطط لحملة فعالية؟"), b]; a.strong = true
        }
        a.chat = c; a.chats = [c]
        let d = Calendar.current.startOfDay(for: Date())
        a.mind.todos = [Todo(text: "إرسال أسماء فريق التغطية", who: "ريم خالد", due: d.addingTimeInterval(-86400)), Todo(text: "الاتصال بالمهندس سيد", who: "سيد", due: d.addingTimeInterval(23 * 3600 + 1800), timed: true), Todo(text: "تسليم تقرير ديسمبر", who: "منى", due: d.addingTimeInterval(3 * 86400)), Todo(text: "تجديد اشتراك المكتبة")]
        a.mind.digests = [Digest(title: "صياغة ملف الصاغة", text: "طلبت صياغة ملف محلات الذهب، وتقرر أن يكون في 4 أقسام، وبقي اعتماد الأسعار.", keys: ["ذهب"], chat: c.id)]
        if let u = a.export(Msg(mine: false, text: "# تقرير\n## قسم\n- نقطة أولى\n| أ | ب |\n|---|---|\n| 1 | 2 |"), .pdf) { try? FileManager.default.removeItem(atPath: "/tmp/aqli.pdf"); try? FileManager.default.copyItem(at: u, to: URL(fileURLWithPath: "/tmp/aqli.pdf")) }
    }
}
#endif
