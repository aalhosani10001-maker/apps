#if DEBUG
import AppKit
import WebKit
/// نسخة الفحص فقط: يشغّل أوامر واجهة من ملف ويصوّر النتيجة
enum SelfTest {
    static func start(_ d: AppDelegate) {
        let env = ProcessInfo.processInfo.environment; guard let out = env["FAHIS_OUT"] else { return }
        let dir = URL(fileURLWithPath: out)
        if env["FAHIS_HOST"] != nil { PhoneHost.shared.start(code: "123456", port: 35777) }
        d.awakeOpen = false
        func snap(_ n: String, _ next: @escaping () -> Void) {
            d.web.takeSnapshot(with: nil) { i, _ in
                if let t = i?.tiffRepresentation, let p = NSBitmapImageRep(data: t)?.representation(using: .png, properties: [:]) { try? p.write(to: dir.appendingPathComponent(n + ".png")) }
                next()
            }
        }
        // كل سطر: اسم|ثواني|أمر
        var steps = (env["FAHIS_STEPS"] ?? "").split(separator: "\n").map { $0.split(separator: "|", maxSplits: 2).map(String.init) }.filter { $0.count == 3 }
        func go() {
            guard !steps.isEmpty else {
                Probe.scanDump(dir); if env["FAHIS_HOST"] == nil { d.write(dir.appendingPathComponent("report.pdf")); DispatchQueue.main.asyncAfter(deadline: .now() + 8) { exit(0) } }; return }
            let s = steps.removeFirst()
            d.web.evaluateJavaScript(s[2]) { v, e in if let e = e { try? "\(s[0]): \(e)\n".appendTo(dir.appendingPathComponent("js.txt")) } else if let v = v { try? "\(s[0]): \(v)\n".appendTo(dir.appendingPathComponent("js.txt")) } }
            DispatchQueue.main.asyncAfter(deadline: .now() + (Double(s[1]) ?? 3)) { snap(s[0], go) }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: go)
    }
}
extension String {
    func appendTo(_ u: URL) throws { try (((try? String(contentsOf: u, encoding: .utf8)) ?? "") + self).write(to: u, atomically: true, encoding: .utf8) }
}
extension Probe {
    static func scanDump(_ dir: URL) {
        let r = scan(deep: false) { _ in }
        if let d = try? JSONSerialization.data(withJSONObject: r, options: [.prettyPrinted, .sortedKeys]) { try? d.write(to: dir.appendingPathComponent("raw.json")) }
    }
}
#endif
