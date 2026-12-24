import Foundation
import UIKit

/// ملف البيانات في مجلد التطبيق (يظهر في تطبيق الملفات) مع نسخة تلقائية لكل يوم
final class Store {
    static let shared = Store()
    let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    private(set) var locked = false
    private var file: URL { docs.appendingPathComponent("liwalay.json") }
    private var backups: URL { docs.appendingPathComponent("النسخ التلقائية", isDirectory: true) }
    private let queue = DispatchQueue(label: "store")
    private let cloud = DispatchQueue(label: "folder")
    private var pending: URL?
    /// يبلّغ الواجهة بحالة المجلد
    var onFolder: (([String: Any]) -> Void)?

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

    // MARK: مجلد الحفظ خارج التطبيق (يبقى بعد حذف التطبيق)
    private static let mainName = "لي وعلي - النسخة الاحتياطية.json"
    private let ud = UserDefaults.standard

    var folderState: [String: Any]? {
        guard let n = ud.string(forKey: "folderName") else { return nil }
        var d: [String: Any] = ["name": n, "at": ud.string(forKey: "folderAt") ?? ""]
        if let e = ud.string(forKey: "folderError") { d["error"] = e }
        return d
    }
    private func stamp(_ d: Date, _ f: String) -> String {
        let x = DateFormatter(); x.locale = Locale(identifier: "en_US_POSIX"); x.calendar = Calendar(identifier: .gregorian); x.dateFormat = f; return x.string(from: d)
    }
    private func readCoordinated(_ u: URL) -> Data? {
        var err: NSError?, out: Data?
        NSFileCoordinator().coordinate(readingItemAt: u, options: [], error: &err) { out = try? Data(contentsOf: $0) } // ينزّل ملف السحابة إن لم يكن على الجهاز
        return out
    }
    private func writeCoordinated(_ data: Data, _ u: URL) throws {
        var err: NSError?, inner: Error?
        NSFileCoordinator().coordinate(writingItemAt: u, options: .forReplacing, error: &err) { do { try data.write(to: $0, options: .atomic) } catch { inner = error } }
        if let e = err ?? (inner as NSError?) { throw e }
    }

    /// يقرأ ما في المجلد المختار دون كتابة أي شيء
    func inspect(_ url: URL, _ done: @escaping ([String: Any]) -> Void) {
        let a = url.resolvingSymlinksInPath().path, own = docs.resolvingSymlinksInPath().path
        if a == own || a.hasPrefix(own + "/") { return done(["own": true]) }
        pending = url
        cloud.async {
            let ok = url.startAccessingSecurityScopedResource(); defer { if ok { url.stopAccessingSecurityScopedResource() } }
            var r: [String: Any] = ["name": url.lastPathComponent]
            let f = url.appendingPathComponent(Self.mainName)
            if let d = self.readCoordinated(f), let t = String(data: d, encoding: .utf8), !t.isEmpty {
                r["json"] = t
                if let m = (try? f.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate { r["at"] = self.stamp(m, "yyyy-MM-dd HH:mm") }
            } else if FileManager.default.fileExists(atPath: f.path) || FileManager.default.fileExists(atPath: url.appendingPathComponent("." + Self.mainName + ".icloud").path) {
                return DispatchQueue.main.async { done(["unreadable": true]) } // موجود ولم ينزل من السحابة: لا نعامله كمجلد فارغ
            }
            DispatchQueue.main.async { done(r) }
        }
    }

    /// يعتمد المجلد، ويضع أي نسخة سابقة جانباً قبل الكتابة
    func useFolder(_ json: String, hasData: Bool) {
        guard let url = pending else { return }
        pending = nil
        let ok = url.startAccessingSecurityScopedResource(); defer { if ok { url.stopAccessingSecurityScopedResource() } }
        do {
            ud.set(try url.bookmarkData(), forKey: "folder"); ud.set(url.lastPathComponent, forKey: "folderName")
            let f = url.appendingPathComponent(Self.mainName)
            if let old = readCoordinated(f), old != Data(json.utf8) {
                let dir = try dailyDir(url); try old.write(to: dir.appendingPathComponent("قبل الاستبدال \(stamp(Date(), "yyyy-MM-dd HHmmss")).json"))
            }
            ud.removeObject(forKey: "folderError")
            hasData ? mirror(json) : onFolder?(folderState ?? [:])
        } catch { folderFailed(error) }
    }
    private func dailyDir(_ u: URL) throws -> URL {
        let d = u.appendingPathComponent("نسخ يومية", isDirectory: true); try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true); return d
    }
    private func folderFailed(_ e: Error) {
        ud.set("\(e.localizedDescription)", forKey: "folderError"); let s = folderState ?? [:]
        DispatchQueue.main.async { self.onFolder?(s) }
    }

    /// يحفظ كامل السجل في المجلد بعد كل تعديل
    func mirror(_ json: String) {
        guard let mark = ud.data(forKey: "folder") else { return }
        let task = UIApplication.shared.beginBackgroundTask()
        cloud.async {
            defer { DispatchQueue.main.async { UIApplication.shared.endBackgroundTask(task) } }
            do {
                var stale = false
                let url = try URL(resolvingBookmarkData: mark, bookmarkDataIsStale: &stale)
                let ok = url.startAccessingSecurityScopedResource(); defer { if ok { url.stopAccessingSecurityScopedResource() } }
                if stale, let m = try? url.bookmarkData() { self.ud.set(m, forKey: "folder") }
                let data = Data(json.utf8), dir = try self.dailyDir(url), fm = FileManager.default
                try self.writeCoordinated(data, url.appendingPathComponent(Self.mainName))
                try data.write(to: dir.appendingPathComponent("liwalay-\(self.stamp(Date(), "yyyy-MM-dd")).json"), options: .atomic)
                let old = ((try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []).filter { $0.lastPathComponent.hasPrefix("liwalay-") }.sorted { $0.lastPathComponent > $1.lastPathComponent }
                for u in old.dropFirst(30) { try? fm.removeItem(at: u) }
                self.ud.set(self.stamp(Date(), "yyyy-MM-dd HH:mm"), forKey: "folderAt"); self.ud.removeObject(forKey: "folderError")
                let s = self.folderState ?? [:]; DispatchQueue.main.async { self.onFolder?(s) }
            } catch { self.folderFailed(error) }
        }
    }

    private func readLock(_ t: String) {
        let o = (try? JSONSerialization.jsonObject(with: Data(t.utf8))) as? [String: Any]
        locked = ((o?["settings"] as? [String: Any])?["lock"] as? Bool) ?? false
    }
}
