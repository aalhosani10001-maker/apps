import Foundation
import Security

/// خزنة الآيفون (سلسلة المفاتيح): تبقى بعد حذف التطبيق، بلا نافذة ملفات ولا أذونات
/// main = آخر حفظ، prev = آخر حفظ من يوم سابق، old = ما كان موجوداً قبل البدء من جديد
final class Vault {
    static let shared = Vault()
    struct Copy { let id: String, at: Date, json: String }
    var onState: (([String: Any]) -> Void)?
    /// في الخزنة بيانات سابقة لم يقرر المستخدم بشأنها: لا نكتب فوقها قبل وضعها جانباً
    var hold = false
    private let queue = DispatchQueue(label: "vault")
    private let service = "com.abdelaziz.bitaqati.vault"

    private func query(_ id: String) -> [String: Any] { [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: id] }

    private func read(_ id: String) -> Copy? {
        var q = query(id); q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data, d.count > 8,
              let raw = try? (d.dropFirst(8) as NSData).decompressed(using: .zlib) as Data, let s = String(data: raw, encoding: .utf8) else { return nil }
        let t = d.prefix(8).reduce(UInt64(0)) { $0 << 8 | UInt64($1) }
        return Copy(id: id, at: Date(timeIntervalSince1970: TimeInterval(t)), json: s)
    }
    private func write(_ id: String, _ json: String, _ at: Date) throws {
        let t = UInt64(at.timeIntervalSince1970)
        var d = Data((0..<8).map { UInt8(truncatingIfNeeded: t >> (56 - 8 * UInt64($0))) })
        d.append(try (Data(json.utf8) as NSData).compressed(using: .zlib) as Data)
        let set: [String: Any] = [kSecValueData as String: d, kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock]
        var st = SecItemUpdate(query(id) as CFDictionary, set as CFDictionary)
        if st == errSecItemNotFound { st = SecItemAdd(query(id).merging(set) { $1 } as CFDictionary, nil) }
        guard st == errSecSuccess else { throw NSError(domain: "vault", code: Int(st)) }
        guard read(id)?.json == json else { throw NSError(domain: "vault-verify", code: 1) } // نتأكد أن المحفوظ يُقرأ فعلاً
    }

    func load() -> Copy? { queue.sync { read("main") } }
    func all() -> [Copy] { queue.sync { ["main", "prev", "old"].compactMap(read) } }

    func save(_ json: String) {
        queue.async {
            do {
                if let m = self.read("main") {
                    if self.hold { try self.write("old", m.json, m.at) } else if !Calendar.current.isDateInToday(m.at) { try self.write("prev", m.json, m.at) }
                }
                self.hold = false
                let now = Date(); try self.write("main", json, now); self.report(["at": Vault.stamp(now)])
            } catch { let e = error as NSError; self.report(["error": "\(e.domain) \(e.code)"]) }
        }
    }
    func clear() { queue.async { ["main", "prev", "old"].forEach { SecItemDelete(self.query($0) as CFDictionary) }; self.hold = false; self.report([:]) } }
    private func report(_ d: [String: Any]) { DispatchQueue.main.async { self.onState?(d) } }
    static func stamp(_ d: Date) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.calendar = Calendar(identifier: .gregorian); f.dateFormat = "yyyy-MM-dd HH:mm"; return f.string(from: d)
    }
}
