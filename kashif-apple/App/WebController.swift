import UIKit
import UniformTypeIdentifiers
import WebKit

/// يعرض الواجهة المحفوظة داخل التطبيق ويربطها بقطعة الفحص وخدمات الآيفون
final class WebController: UIViewController, WKNavigationDelegate, WKScriptMessageHandler, UIDocumentPickerDelegate {
    private var web: WKWebView!
    private let link = Link()
    private let cloud = Cloud()
    private let www = Bundle.main.bundleURL.appendingPathComponent("www", isDirectory: true)
    private var crashes = 0
    private var picker: UIDocumentPickerViewController?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(named: "LaunchBG")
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
        link.send = { [weak self] k, d in self?.reply(k, d) }
        start()
    }
    private func start() {
        let u = web.configuration.userContentController
        u.removeAllUserScripts()
        var js = "window.__DIAG__=\(quote("iOS \(UIDevice.current.systemVersion) restarts \(crashes)"));"
        if let t = Store.shared.load() { js += "window.__BOOT__=\(quote(t));" }
        u.addUserScript(WKUserScript(source: js, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        web.loadFileURL(www.appendingPathComponent("index.html"), allowingReadAccessTo: www)
    }
    private func quote(_ s: String) -> String {
        let d = (try? JSONSerialization.data(withJSONObject: [s])) ?? Data("[\"\"]".utf8)
        return String(String(decoding: d, as: UTF8.self).dropFirst().dropLast())
            .replacingOccurrences(of: "\u{2028}", with: "\\u2028").replacingOccurrences(of: "\u{2029}", with: "\\u2029")
    }
    private func reply(_ k: String, _ d: [String: Any]) {
        guard let j = try? JSONSerialization.data(withJSONObject: d) else { return }
        let s = String(decoding: j, as: UTF8.self).replacingOccurrences(of: "\u{2028}", with: " ").replacingOccurrences(of: "\u{2029}", with: " ")
        DispatchQueue.main.async { self.web.evaluateJavaScript("fromApp('\(k)',\(s));1") }
    }
    private func fail(_ e: Error) { reply("error", ["text": "\(e)"]) }

    func userContentController(_ u: WKUserContentController, didReceive m: WKScriptMessage) {
        guard m.frameInfo.isMainFrame, let b = m.body as? [String: Any], let cmd = b["cmd"] as? String else { return }
        switch cmd {
        case "bleScan": link.scan()
        case "bleStop": link.stopScan()
        case "connect":
            if let h = b["host"] as? String { link.connect(host: h, port: b["port"] as? Int ?? 35000) }
            else if let s = b["id"] as? String, let id = UUID(uuidString: s) { link.connect(id: id) }
        case "write": link.write(b["text"] as? String ?? "")
        case "disconnect": link.close()
        case "awake": UIApplication.shared.isIdleTimerDisabled = b["on"] as? Bool ?? false
        case "save": Store.shared.save(b["json"] as? String ?? "") { [weak self] e in if let e = e { self?.fail(e) } }
        case "keepDamaged": Store.shared.keepDamaged()
        case "cloud":
            let id = b["id"] as? Int ?? 0
            cloud.run(b["op"] as? String ?? "", b, from: self) { [weak self] why, body in self?.reply("cloud", why == nil ? ["id": id, "ok": true, "body": body] : ["id": id, "ok": false, "why": why ?? ""]) }
        case "openURL": openWeb(URL(string: b["url"] as? String ?? ""))
        case "copy": UIPasteboard.general.string = b["text"] as? String
        case "theme":
            let t = b["theme"] as? String
            view.window?.overrideUserInterfaceStyle = t == "dark" ? .dark : t == "light" ? .light : .unspecified
        case "pdf": do { share(try PDFMaker.make(web, name: safe(b["name"] as? String ?? "report"))) } catch { fail(error) }
        case "share":
            let f = FileManager.default.temporaryDirectory.appendingPathComponent(safe(b["name"] as? String ?? "file"))
            do { try Data((b["text"] as? String ?? "").utf8).write(to: f, options: .atomic); share(f) } catch { fail(error) }
        case "importFile":
            let p = UIDocumentPickerViewController(forOpeningContentTypes: [.json, .text, .data], asCopy: true)
            p.delegate = self; picker = p; present(p, animated: true)
        default: break
        }
    }
    private func openWeb(_ u: URL?) { if let u = u, u.scheme == "https" { UIApplication.shared.open(u) } }
    private func safe(_ s: String) -> String { String(s.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-").prefix(90)) }
    private func share(_ f: URL) {
        let a = UIActivityViewController(activityItems: [f], applicationActivities: nil)
        a.popoverPresentationController?.sourceView = view
        a.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: 90, width: 1, height: 1)
        present(a, animated: true)
    }
    func documentPicker(_ p: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        picker = nil
        if let u = urls.first { reply("imported", ["json": (try? String(contentsOf: u, encoding: .utf8)) ?? ""]) }
    }
    func documentPickerWasCancelled(_ p: UIDocumentPickerViewController) { picker = nil }

    func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if a.navigationType == .linkActivated { openWeb(a.request.url); return decisionHandler(.cancel) }
        decisionHandler(a.request.url?.isFileURL == true || a.request.url?.scheme == "about" ? .allow : .cancel)
    }
    func webViewWebContentProcessDidTerminate(_ w: WKWebView) { crashes += 1; link.close(); start() }
    func webView(_ w: WKWebView, didFinish n: WKNavigation!) {
        #if DEBUG
        if let js = UserDefaults.standard.string(forKey: "js") {
            w.evaluateJavaScript(js) { r, e in try? "\(String(describing: r)) \(String(describing: e))".write(to: Store.shared.docs.appendingPathComponent("js.txt"), atomically: true, encoding: .utf8) }
        }
        #endif
    }
}
private final class Weak: NSObject, WKScriptMessageHandler {
    weak var t: WKScriptMessageHandler?
    init(_ t: WKScriptMessageHandler) { self.t = t }
    func userContentController(_ u: WKUserContentController, didReceive m: WKScriptMessage) { t?.userContentController(u, didReceive: m) }
}
