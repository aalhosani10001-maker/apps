import AppKit
import WebKit

final class AppDelegate: NSObject, NSApplicationDelegate, WKScriptMessageHandler, WKNavigationDelegate {
    var win: NSWindow!, web: WKWebView!, awake: NSObjectProtocol?

    func applicationDidFinishLaunching(_ n: Notification) {
        menu()
        let c = WKWebViewConfiguration(); c.userContentController.add(self, name: "app")
        var js = "window.__KIND__='mac';"; if let t = Store.shared.load() { js += "window.__BOOT__=\(Store.quote(t));" }
        c.userContentController.addUserScript(WKUserScript(source: js, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        web = WKWebView(frame: .zero, configuration: c); web.navigationDelegate = self; web.allowsMagnification = false; web.setValue(false, forKey: "drawsBackground")
        win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1120, height: 760), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        win.title = "فاحص الماك"; win.minSize = NSSize(width: 720, height: 560); win.contentView = web; win.isReleasedWhenClosed = false; win.center(); win.setFrameAutosaveName("main")
        win.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true)
        let www = Bundle.main.resourceURL!.appendingPathComponent("www", isDirectory: true)
        web.loadFileURL(www.appendingPathComponent("index.html"), allowingReadAccessTo: www)
        PhoneHost.shared.onState = { [weak self] d in self?.send("phone", d) }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ n: Notification) { Stress.shared.stop() }

    func send(_ ev: String, _ d: [String: Any]) {
        guard JSONSerialization.isValidJSONObject(d), let j = try? JSONSerialization.data(withJSONObject: d) else { return }
        let s = String(decoding: j, as: UTF8.self).replacingOccurrences(of: "\u{2028}", with: " ").replacingOccurrences(of: "\u{2029}", with: " ")
        DispatchQueue.main.async { self.web.evaluateJavaScript("fromApp('\(ev)',\(s))") }
    }
    func userContentController(_ u: WKUserContentController, didReceive m: WKScriptMessage) {
        guard m.frameInfo.isMainFrame, let b = m.body as? [String: Any], let ev = b["ev"] as? String else { return }
        switch ev {
        case "mac": Core.shared.handle(b, from: "window") { [weak self] d in self?.send("mac", d) }
        case "save": Store.shared.save(b["json"] as? String ?? "")
        case "copy": NSPasteboard.general.clearContents(); NSPasteboard.general.setString(b["text"] as? String ?? "", forType: .string)
        case "open": if let s = b["url"] as? String, let l = URL(string: s), ["https", "x-apple.systempreferences"].contains(l.scheme ?? "") { NSWorkspace.shared.open(l) }
        case "phoneOn": PhoneHost.shared.start()
        case "phoneOff": PhoneHost.shared.stop()
        case "awake":
            if b["on"] as? Bool == true { if awake == nil { awake = ProcessInfo.processInfo.beginActivity(options: [.idleDisplaySleepDisabled, .userInitiated], reason: "فحص") } }
            else if let a = awake { ProcessInfo.processInfo.endActivity(a); awake = nil }
        case "pdf": pdf(b["name"] as? String ?? "report")
        case "share": saveText(b["name"] as? String ?? "file", b["text"] as? String ?? "")
        default: break
        }
    }
    func webView(_ w: WKWebView, didFinish n: WKNavigation!) {
        #if DEBUG
        SelfTest.start(self)
        #endif
    }

    // MARK: الملفات
    private func pick(_ name: String, _ ext: String, _ done: @escaping (URL) -> Void) {
        let p = NSSavePanel(); p.nameFieldStringValue = name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-") + "." + ext
        p.beginSheetModal(for: win) { r in if r == .OK, let u = p.url { done(u) } else { self.send("saved", ["ok": false]) } }
    }
    func pdf(_ name: String) { pick(name, "pdf") { u in self.write(u) } }
    private var target: URL?
    func write(_ u: URL) {
        let i = NSPrintInfo(dictionary: [.jobDisposition: NSPrintInfo.JobDisposition.save, .jobSavingURL: u])
        i.paperSize = NSSize(width: 595.2, height: 841.8); i.topMargin = 32; i.bottomMargin = 36; i.leftMargin = 32; i.rightMargin = 32
        i.isHorizontallyCentered = false; i.isVerticallyCentered = false; i.horizontalPagination = .fit; i.verticalPagination = .automatic
        let o = web.printOperation(with: i); o.showsPrintPanel = false; o.showsProgressPanel = false; o.view?.frame = NSRect(x: 0, y: 0, width: 595, height: 842)
        target = u; o.runModal(for: win, delegate: self, didRun: #selector(printed(_:ok:ctx:)), contextInfo: nil)
    }
    @objc func printed(_ o: NSPrintOperation, ok: Bool, ctx: UnsafeMutableRawPointer?) {
        send("saved", ["ok": ok]); if ok, let u = target, awakeOpen { NSWorkspace.shared.activateFileViewerSelecting([u]) }
    }
    var awakeOpen = true
    private func saveText(_ name: String, _ t: String) { pick(name, "json") { u in let ok = (try? Data(t.utf8).write(to: u, options: .atomic)) != nil; self.send("saved", ["ok": ok]) } }

    private func menu() {
        let m = NSMenu(), a = NSMenuItem(), e = NSMenuItem(); m.addItem(a); m.addItem(e)
        let am = NSMenu(); am.addItem(withTitle: "إخفاء", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h"); am.addItem(withTitle: "إنهاء فاحص الماك", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"); a.submenu = am
        let em = NSMenu(title: "تحرير"); em.addItem(withTitle: "قص", action: #selector(NSText.cut(_:)), keyEquivalent: "x"); em.addItem(withTitle: "نسخ", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        em.addItem(withTitle: "لصق", action: #selector(NSText.paste(_:)), keyEquivalent: "v"); em.addItem(withTitle: "تحديد الكل", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"); e.submenu = em
        NSApp.mainMenu = m
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
