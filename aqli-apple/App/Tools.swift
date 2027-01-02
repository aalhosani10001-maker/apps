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
            if let i = UIImage(data: d) { return see(i) }
            if ["rtf", "html", "htm"].contains(ext) {
                if ext == "rtf" { return (try? NSAttributedString(data: d, options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil))?.string ?? "" }
                return Web.page(String(decoding: d, as: UTF8.self))
            }
            if d.prefix(4) == Data([0x50, 0x4B, 3, 4]) { return Zip.word(d) ?? "" }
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

/// خزنة الآيفون: الذاكرة ترجع حتى بعد حذف التطبيق
enum Vault {
    private static let q = DispatchQueue(label: "vault")
    private static func key() -> [String: Any] { [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "com.abdelaziz.aqli.vault", kSecAttrAccount as String: "mind"] }
    static func load() -> Data? {
        var k = key(); k[kSecReturnData as String] = true; var o: AnyObject?
        guard SecItemCopyMatching(k as CFDictionary, &o) == errSecSuccess, let d = o as? Data else { return nil }
        return try? (d as NSData).decompressed(using: .zlib) as Data
    }
    static func save(_ d: Data) {
        q.async {
            guard let z = try? (d as NSData).compressed(using: .zlib) as Data else { return }
            let set: [String: Any] = [kSecValueData as String: z, kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock]
            if SecItemUpdate(key() as CFDictionary, set as CFDictionary) == errSecItemNotFound { SecItemAdd(key().merging(set) { $1 } as CFDictionary, nil) }
        }
    }
    static func clear() { q.async { SecItemDelete(key() as CFDictionary) } }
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

struct ShareItem: Identifiable { let id = UUID(); let value: Any }
struct ShareSheet: UIViewControllerRepresentable {
    let value: Any
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: [value], applicationActivities: nil) }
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
        a.chat = c; a.chats = [c]
    }
}
#endif
