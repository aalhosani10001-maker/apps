import Foundation

/// ملف البيانات في مجلد التطبيق (يظهر في تطبيق الملفات) مع نسخة تلقائية لكل يوم
final class Store {
    static let shared = Store()
    let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    private(set) var locked = false
    private var file: URL { docs.appendingPathComponent("liwalay.json") }
    private var backups: URL { docs.appendingPathComponent("النسخ التلقائية", isDirectory: true) }
    private let queue = DispatchQueue(label: "store")

    func load() -> String? {
        guard let t = try? String(contentsOf: file, encoding: .utf8), !t.isEmpty else { return nil }
        readLock(t); return t
    }

    func save(_ json: String) throws {
        readLock(json)
        try queue.sync {
            let data = Data(json.utf8)
            try data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            let fm = FileManager.default
            try fm.createDirectory(at: backups, withIntermediateDirectories: true)
            let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
            try data.write(to: backups.appendingPathComponent("liwalay-\(f.string(from: Date())).json"), options: .atomic)
            let old = try fm.contentsOfDirectory(at: backups, includingPropertiesForKeys: nil).filter { $0.lastPathComponent.hasPrefix("liwalay-") }.sorted { $0.lastPathComponent > $1.lastPathComponent }
            for u in old.dropFirst(14) { try? fm.removeItem(at: u) }
        }
    }

    /// ملف لم يُقرأ: تُحفظ نسخة منه قبل أي كتابة جديدة
    func keepDamaged() {
        let to = docs.appendingPathComponent("liwalay-damaged-\(Int(Date().timeIntervalSince1970)).json")
        try? FileManager.default.copyItem(at: file, to: to)
    }

    private func readLock(_ t: String) {
        let o = (try? JSONSerialization.jsonObject(with: Data(t.utf8))) as? [String: Any]
        locked = ((o?["settings"] as? [String: Any])?["lock"] as? Bool) ?? false
    }
}
