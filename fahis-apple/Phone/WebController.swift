import UIKit
import WebKit

/// غلاف الآيفون: يعرض الواجهة نفسها ويوصل أوامرها للماك
final class WebController: UIViewController, WKNavigationDelegate, WKScriptMessageHandler {
    private var web: WKWebView!
    private let www = Bundle.main.bundleURL.appendingPathComponent("www", isDirectory: true)

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(named: "LaunchBG")
        let c = WKWebViewConfiguration(); c.userContentController.add(Weak(self), name: "app")
        web = WKWebView(frame: view.bounds, configuration: c); web.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        web.navigationDelegate = self; web.isOpaque = false; web.backgroundColor = view.backgroundColor
        web.scrollView.contentInsetAdjustmentBehavior = .never; web.allowsLinkPreview = false; view.addSubview(web)
        MacLink.shared.onEvent = { [weak self] e, d in self?.send(e, d) }
        start()
    }
    private func start() {
        let u = web.configuration.userContentController; u.removeAllUserScripts()
        let zip = Bundle.main.url(forResource: "FahisMac", withExtension: "zip", subdirectory: "MacPkg") != nil
        var js = "window.__KIND__='phone';window.__MACZIP__=\(zip);"; if let t = Store.shared.load() { js += "window.__BOOT__=\(Store.quote(t));" }
        u.addUserScript(WKUserScript(source: js, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        web.loadFileURL(www.appendingPathComponent("index.html"), allowingReadAccessTo: www)
    }
    func webViewWebContentProcessDidTerminate(_ w: WKWebView) { start() }
    private func send(_ ev: String, _ d: [String: Any]) {
        guard JSONSerialization.isValidJSONObject(d), let j = try? JSONSerialization.data(withJSONObject: d) else { return }
        let s = String(decoding: j, as: UTF8.self).replacingOccurrences(of: "\u{2028}", with: " ").replacingOccurrences(of: "\u{2029}", with: " ")
        DispatchQueue.main.async { self.web.evaluateJavaScript("fromApp('\(ev)',\(s))") }
    }
    func userContentController(_ u: WKUserContentController, didReceive m: WKScriptMessage) {
        guard m.frameInfo.isMainFrame, let b = m.body as? [String: Any], let ev = b["ev"] as? String else { return }
        switch ev {
        case "mac": MacLink.shared.send(b)
        case "browse": MacLink.shared.browse()
        case "stopBrowse": MacLink.shared.stopBrowse()
        case "connect": MacLink.shared.connect(b["mac"] as? String ?? "", host: b["host"] as? String ?? "", port: b["port"] as? Int ?? 0, code: b["code"] as? String ?? "")
        case "disconnect": MacLink.shared.close()
        case "save": Store.shared.save(b["json"] as? String ?? "")
        case "copy": UIPasteboard.general.string = b["text"] as? String
        case "open": if let s = b["url"] as? String, let l = URL(string: s), l.scheme == "https" { UIApplication.shared.open(l) }
        case "settings": if let l = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(l) }
        case "awake": UIApplication.shared.isIdleTimerDisabled = b["on"] as? Bool ?? false
        case "pdf":
            do { share(try PDFMaker.make(web, name: safe(b["name"] as? String ?? "report"))); send("saved", ["ok": true]) } catch { send("saved", ["ok": false]) }
        case "share":
            let f = FileManager.default.temporaryDirectory.appendingPathComponent(safe(b["name"] as? String ?? "file") + ".json")
            do { try Data((b["text"] as? String ?? "").utf8).write(to: f, options: .atomic); share(f) } catch { send("saved", ["ok": false]) }
        case "sendMacApp":
            guard let z = Bundle.main.url(forResource: "FahisMac", withExtension: "zip", subdirectory: "MacPkg") else { return }
            let f = FileManager.default.temporaryDirectory.appendingPathComponent("فاحص الماك.zip"); try? FileManager.default.removeItem(at: f)
            do { try FileManager.default.copyItem(at: z, to: f); share(f) } catch { send("saved", ["ok": false]) }
        default: break
        }
    }
    private func safe(_ s: String) -> String { String(s.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-").prefix(90)) }
    private func share(_ f: URL) {
        let a = UIActivityViewController(activityItems: [f], applicationActivities: nil)
        a.popoverPresentationController?.sourceView = view; a.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: 90, width: 1, height: 1)
        present(a, animated: true)
    }
    #if DEBUG
    func webView(_ w: WKWebView, didFinish n: WKNavigation!) {
        let a = ProcessInfo.processInfo.arguments
        if let i = a.firstIndex(of: "-js"), i + 1 < a.count { DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { w.evaluateJavaScript(a[i + 1]) { v, e in
            try? "\(String(describing: v)) \(String(describing: e))".write(to: Store.shared.dir.appendingPathComponent("js.txt"), atomically: true, encoding: .utf8) } } }
    }
    #endif
}
private final class Weak: NSObject, WKScriptMessageHandler {
    weak var t: WebController?; init(_ t: WebController) { self.t = t }
    func userContentController(_ u: WKUserContentController, didReceive m: WKScriptMessage) { t?.userContentController(u, didReceive: m) }
}
