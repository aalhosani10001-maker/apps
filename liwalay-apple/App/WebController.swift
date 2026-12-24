import ContactsUI
import LocalAuthentication
import UIKit
import UniformTypeIdentifiers
import UserNotifications
import WebKit

/// يعرض الواجهة المحفوظة داخل التطبيق ويربطها بخدمات الآيفون. لا يتصل بالإنترنت.
final class WebController: UIViewController, WKNavigationDelegate, WKScriptMessageHandler, CNContactPickerDelegate, UIDocumentPickerDelegate {
    private var web: WKWebView!
    private let www = Bundle.main.bundleURL.appendingPathComponent("www", isDirectory: true)
    private var crashes = 0
    private var finished = false
    private var picker: UIDocumentPickerViewController?
    private var trace: [String] = []
    private let t0 = Date()
    /// خط زمني للفتح: يظهر في سجل التشخيص، ويُكتب ملفاً في نسخة الفحص
    private func mark(_ s: String) {
        let line = String(format: "%.2f ", Date().timeIntervalSince(t0)) + s
        trace.append(line); if trace.count > 80 { trace.removeFirst() }
        if finished { reply("log", ["text": line]) }
        #if DEBUG
        let all = Store.shared.docs.appendingPathComponent("trace-all.txt")
        try? (((try? String(contentsOf: all, encoding: .utf8)) ?? "") + line + "\n").write(to: all, atomically: true, encoding: .utf8)
        try? trace.joined(separator: "\n").write(to: Store.shared.docs.appendingPathComponent("trace.txt"), atomically: true, encoding: .utf8)
        #endif
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        mark("start")
        view.backgroundColor = UIColor(red: 0.055, green: 0.204, blue: 0.251, alpha: 1)
        let c = WKWebViewConfiguration()
        c.userContentController.add(Weak(self), name: "app")
        web = WKWebView(frame: view.bounds, configuration: c)
        web.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        web.navigationDelegate = self
        web.isOpaque = false
        web.backgroundColor = view.backgroundColor
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.allowsLinkPreview = false
        view.addSubview(web)
        Vault.shared.onState = { [weak self] d in self?.mark("vault \(d)"); self?.reply("vault", d) }
        start()
    }
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    private func start() {
        let u = web.configuration.userContentController
        u.removeAllUserScripts()
        var js = "window.__DIAG__=\(quote("iOS \(UIDevice.current.systemVersion) restarts \(crashes)"));"
        if let t = Store.shared.load() { js += "window.__BOOT__=\(quote(t));" }
        // بعد إعادة التثبيت: لا بيانات هنا، وفي الخزنة نسخة سابقة ← نعرضها ولا نكتب فوقها
        if let v = Vault.shared.load() {
            js += "window.__VAULTAT__=\(quote(Vault.stamp(v.at)));"
            if !hasRecords(Store.shared.load()) { Vault.shared.hold = true; js += "window.__VAULT__=\(quote(v.json));" }
        }
        u.addUserScript(WKUserScript(source: js, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        web.loadFileURL(www.appendingPathComponent("index.html"), allowingReadAccessTo: www)
        mark("load")
    }

    private func hasRecords(_ t: String?) -> Bool {
        guard let t = t, let o = (try? JSONSerialization.jsonObject(with: Data(t.utf8))) as? [String: Any] else { return false }
        return ((o["debts"] as? [Any])?.count ?? 0) + ((o["circles"] as? [Any])?.count ?? 0) > 0
    }
    private func quote(_ s: String) -> String {
        let d = (try? JSONSerialization.data(withJSONObject: [s])) ?? Data("[\"\"]".utf8)
        return String(String(decoding: d, as: UTF8.self).dropFirst().dropLast())
            .replacingOccurrences(of: "\u{2028}", with: "\\u2028").replacingOccurrences(of: "\u{2029}", with: "\\u2029")
    }
    private func reply(_ cmd: String, _ d: [String: Any]) {
        guard let j = try? JSONSerialization.data(withJSONObject: d) else { return }
        DispatchQueue.main.async { self.web.evaluateJavaScript("fromApp('\(cmd)',\(String(decoding: j, as: UTF8.self)))") }
    }
    private func fail(_ e: Error) { reply("error", ["text": "\(e)"]) }

    // MARK: أوامر الواجهة
    func userContentController(_ u: WKUserContentController, didReceive m: WKScriptMessage) {
        guard m.frameInfo.isMainFrame, let b = m.body as? [String: Any], let cmd = b["cmd"] as? String else { return }
        switch cmd {
        case "save":
            let j = b["json"] as? String ?? ""
            do { try Store.shared.save(j) } catch { fail(error) }
            if b["data"] as? Bool == true { Vault.shared.save(j) } // السجل الفارغ لا يُكتب فوق المحفوظ
        case "vaultAccept": Vault.shared.hold = false
        case "vaultClear": Vault.shared.clear()
        case "vaultList": reply("vaultList", ["items": Vault.shared.all().map { ["id": $0.id, "at": Vault.stamp($0.at), "json": $0.json] }])
        case "importFile": // نسخة من الملف: الفتح في المكان لا يرجع للتطبيق مع بعض طرق التثبيت
            let p = UIDocumentPickerViewController(forOpeningContentTypes: [.json, .text, .data], asCopy: true)
            p.delegate = self; picker = p; mark("import open"); present(p, animated: true)
        case "keepDamaged": Store.shared.keepDamaged()
        case "haptic": UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case "copy": UIPasteboard.general.string = b["text"] as? String
        case "theme":
            let t = b["theme"] as? String
            view.window?.overrideUserInterfaceStyle = t == "dark" ? .dark : t == "light" ? .light : .unspecified
        case "open": if let s = b["url"] as? String, let l = URL(string: s), l.scheme == "https" { UIApplication.shared.open(l) }
        case "pdf":
            do { share(try PDFMaker.make(web, name: safe(b["name"] as? String ?? "report"))) } catch { fail(error) }
        case "share":
            let f = FileManager.default.temporaryDirectory.appendingPathComponent(safe(b["name"] as? String ?? "file"))
            do { try Data((b["text"] as? String ?? "").utf8).write(to: f, options: .atomic); share(f) } catch { fail(error) }
        case "contact":
            let p = CNContactPickerViewController(); p.delegate = self
            p.displayedPropertyKeys = [CNContactPhoneNumbersKey]; present(p, animated: true)
        case "auth": auth(b["reason"] as? String ?? "", b["tag"] as? String ?? "")
        case "askNotify":
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { ok, _ in self.reply("notify", ["ok": ok]) }
        case "notify": schedule(b["items"] as? [[String: Any]] ?? [])
        default: break
        }
    }
    private func safe(_ s: String) -> String { String(s.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-").prefix(90)) }

    private func share(_ f: URL) {
        let a = UIActivityViewController(activityItems: [f], applicationActivities: nil)
        a.popoverPresentationController?.sourceView = view
        a.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: 90, width: 1, height: 1)
        present(a, animated: true)
    }
    private func auth(_ reason: String, _ tag: String) {
        let c = LAContext()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            var e: NSError?
            // لا رمز على الجهاز إطلاقاً: لا نحبس المستخدم خارج بياناته
            guard c.canEvaluatePolicy(.deviceOwnerAuthentication, error: &e) else {
                return self.reply("auth", ["ok": tag == "unlock" && e?.code == LAError.passcodeNotSet.rawValue, "tag": tag])
            }
            c.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { ok, _ in self.reply("auth", ["ok": ok, "tag": tag]) }
        }
    }
    private func schedule(_ items: [[String: Any]]) {
        let n = UNUserNotificationCenter.current()
        n.removeAllPendingNotificationRequests()
        for (i, x) in items.prefix(60).enumerated() {
            guard let d = (x["date"] as? String)?.split(separator: "-").compactMap({ Int($0) }), d.count == 3 else { continue }
            let k = UNMutableNotificationContent()
            k.title = x["title"] as? String ?? ""; k.body = x["body"] as? String ?? ""; k.sound = .default
            var w = DateComponents(); w.calendar = Calendar(identifier: .gregorian)
            w.year = d[0]; w.month = d[1]; w.day = d[2]; w.hour = x["hour"] as? Int ?? 9
            n.add(UNNotificationRequest(identifier: "due\(i)", content: k, trigger: UNCalendarNotificationTrigger(dateMatching: w, repeats: false)))
        }
    }
    func documentPicker(_ p: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { mark("didPick \(urls.map { $0.lastPathComponent })"); picker = nil; if let u = urls.first { picked(u) } }
    func documentPickerWasCancelled(_ p: UIDocumentPickerViewController) { mark("cancelled"); picker = nil }
    private func picked(_ u: URL) {
        let ok = u.startAccessingSecurityScopedResource(); defer { if ok { u.stopAccessingSecurityScopedResource() } }
        do { reply("imported", ["json": try String(contentsOf: u, encoding: .utf8)]) } catch { mark("import failed \(error)"); reply("imported", ["json": ""]) }
    }
    func contactPicker(_ p: CNContactPickerViewController, didSelect c: CNContact) {
        reply("contact", ["name": CNContactFormatter.string(from: c, style: .fullName) ?? c.organizationName, "phone": c.phoneNumbers.first?.value.stringValue ?? ""])
    }

    // MARK: التصفح
    func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        decisionHandler(a.request.url?.isFileURL == true || a.request.url?.scheme == "about" ? .allow : .cancel)
    }
    func webViewWebContentProcessDidTerminate(_ w: WKWebView) { crashes += 1; mark("terminated"); start() }
    func webView(_ w: WKWebView, didStartProvisionalNavigation n: WKNavigation!) { mark("provisional") }
    func webView(_ w: WKWebView, didCommit n: WKNavigation!) { mark("commit") }
    func webView(_ w: WKWebView, didFail n: WKNavigation!, withError e: Error) { mark("fail \(e)") }
    func webView(_ w: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) { mark("fail0 \(e)") }
    func webView(_ w: WKWebView, didFinish n: WKNavigation!) {
        mark("finish")
        finished = true
        w.evaluateJavaScript("window.__DIAG__+=\(quote("\n" + trace.joined(separator: "\n")));1")
        #if DEBUG
        // لفحص المحاكي فقط: -js "كود" و -pdf "نوع"
        let d = UserDefaults.standard
        if let js = d.string(forKey: "js") ?? ProcessInfo.processInfo.environment["LIW_JS"] { w.evaluateJavaScript(js) { r, e in
            try? "\(String(describing: r)) \(String(describing: e))".write(to: Store.shared.docs.appendingPathComponent("js.txt"), atomically: true, encoding: .utf8) } }
        if let k = d.string(forKey: "pdf") {
            w.evaluateJavaScript("document.getElementById('paper').innerHTML=R.build('\(k)','',true);1")
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                do { let u = try PDFMaker.make(w, name: "test"); try Data(contentsOf: u).write(to: Store.shared.docs.appendingPathComponent("test.pdf")); self.share(u) }
                catch { try? "\(error)".write(to: Store.shared.docs.appendingPathComponent("pdf-error.txt"), atomically: true, encoding: .utf8) }
            }
        }
        #endif
    }
}

private final class Weak: NSObject, WKScriptMessageHandler {
    weak var t: WKScriptMessageHandler?
    init(_ t: WKScriptMessageHandler) { self.t = t }
    func userContentController(_ u: WKUserContentController, didReceive m: WKScriptMessage) { t?.userContentController(u, didReceive: m) }
}
