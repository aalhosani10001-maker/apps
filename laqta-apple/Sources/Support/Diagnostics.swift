import Foundation

private var crashFD: Int32 = -1

private func writeCrash(_ s: String) {
    guard crashFD >= 0 else { return }
    s.withCString { p in _ = write(crashFD, p, strlen(p)) }
}

private func crashSignalHandler(_ sig: Int32) {
    writeCrash("عطل: إشارة \(sig)\n")
    writeCrash(Thread.callStackSymbols.prefix(30).joined(separator: "\n") + "\n")
    signal(sig, SIG_DFL)
    raise(sig)
}

/// سجل التشخيص ومبلّغ الأعطال (يُنسخ من الإعدادات عند أي مشكلة).
final class Diag {
    static let shared = Diag()
    private let q = DispatchQueue(label: "laqta.diag")
    private var lines: [String] = []
    let dir: URL
    private(set) var lastCrash: String?

    private init() {
        dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Laqta", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if let s = try? String(contentsOf: logURL, encoding: .utf8) {
            lines = Array(s.components(separatedBy: "\n").suffix(300))
        }
    }

    var logURL: URL { dir.appendingPathComponent("diag.log") }
    private var crashURL: URL { dir.appendingPathComponent("crash.txt") }
    private var lastCrashURL: URL { dir.appendingPathComponent("last-crash.txt") }

    var appVersion: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(v) (\(b))"
    }

    func installCrashHandlers() {
        let fm = FileManager.default
        if let s = try? String(contentsOf: crashURL, encoding: .utf8), !s.isEmpty {
            lastCrash = s
            try? s.write(to: lastCrashURL, atomically: true, encoding: .utf8)
        } else if let s = try? String(contentsOf: lastCrashURL, encoding: .utf8) {
            lastCrash = s
        }
        try? fm.removeItem(at: crashURL)
        fm.createFile(atPath: crashURL.path, contents: nil)
        crashFD = open(crashURL.path, O_WRONLY | O_APPEND)
        NSSetUncaughtExceptionHandler { e in
            writeCrash("استثناء: \(e.name.rawValue) — \(e.reason ?? "")\n")
            writeCrash(e.callStackSymbols.prefix(30).joined(separator: "\n") + "\n")
        }
        for s in [SIGABRT, SIGSEGV, SIGBUS, SIGILL, SIGTRAP, SIGFPE] {
            signal(s, crashSignalHandler)
        }
    }

    /// هل حدث عطل في التشغيل السابق مباشرة؟
    var crashedLastRun: Bool {
        guard let a = try? FileManager.default.attributesOfItem(atPath: lastCrashURL.path),
              let d = a[.modificationDate] as? Date else { return false }
        return Date().timeIntervalSince(d) < 5
    }

    func clearLastCrash() {
        lastCrash = nil
        try? FileManager.default.removeItem(at: lastCrashURL)
    }

    func log(_ s: String) {
        let df = DateFormatter()
        df.dateFormat = "MM-dd HH:mm:ss"
        let line = "\(df.string(from: Date())) \(s)"
        q.async {
            self.lines.append(line)
            if self.lines.count > 300 { self.lines.removeFirst(self.lines.count - 300) }
            try? self.lines.joined(separator: "\n").write(to: self.logURL, atomically: true, encoding: .utf8)
        }
    }

    func report() -> String {
        var r = "لقطة \(appVersion)\n\(Platform.deviceInfo)\n"
        if let c = lastCrash { r += "\n— آخر عطل —\n\(c)\n" }
        r += "\n— آخر الأحداث —\n"
        r += q.sync { lines.suffix(80).joined(separator: "\n") }
        return r
    }
}
