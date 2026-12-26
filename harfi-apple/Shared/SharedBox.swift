import Foundation
import Security

/// ما يتبادله التطبيق والكيبورد: الإعدادات والحافظة والكلمات المتعلمة وتقرير الكيبورد.
/// بعد التوقيع الخارجي تتغير المعرّفات، لذلك نقرأ المسموح من ملف التوقيع ونجرّب كل القنوات.
enum SharedBox {
    static func save(_ c: Config) { local.set(try? JSONEncoder().encode(c), forKey: "config"); write(c, "config") }
    static func config() -> Config {
        var all = blobs("config").compactMap(Config.decode)
        if let d = local.data(forKey: "config"), let c = Config.decode(d) { all.append(c) }
        return all.max { $0.updated < $1.updated } ?? Config()
    }
    static func save(_ v: ClipBox) { local.set(try? JSONEncoder().encode(v), forKey: "clips"); write(v, "clips") }
    static func clips() -> ClipBox { newest("clips", \.updated) ?? ClipBox() }
    static func save(_ v: Learned) { local.set(try? JSONEncoder().encode(v), forKey: "learned"); write(v, "learned", keychain: false) }
    static func learned() -> Learned { newest("learned", \.updated) ?? Learned() }
    static func save(_ r: KeyboardReport) { write(r, "report") }
    static func report() -> KeyboardReport? { newest("report", \.date) }

    private static let local = UserDefaults.standard
    private static func newest<T: Decodable>(_ name: String, _ date: (T) -> Date) -> T? {
        var all = blobs(name)
        if let d = local.data(forKey: name) { all.append(d) }
        return all.compactMap { try? JSONDecoder().decode(T.self, from: $0) }.max { date($0) < date($1) }
    }

    static var channels: String { "مجموعات \(folders.count)، مفاتيح \(keyGroups.count)" }

    // MARK: ملف التوقيع
    private static let entitlements: [String: Any] = {
        var dirs = [Bundle.main.bundleURL]
        if Bundle.main.bundleURL.pathExtension == "appex" {
            dirs.append(Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent())
        }
        for d in dirs {
            guard let raw = try? Data(contentsOf: d.appendingPathComponent("embedded.mobileprovision")),
                  let a = raw.range(of: Data("<?xml".utf8)),
                  let b = raw.range(of: Data("</plist>".utf8), in: a.lowerBound..<raw.endIndex),
                  let plist = try? PropertyListSerialization.propertyList(from: raw.subdata(in: a.lowerBound..<b.upperBound), format: nil) as? [String: Any],
                  let e = plist["Entitlements"] as? [String: Any] else { continue }
            return e
        }
        return [:]
    }()

    private static let folders: [URL] = {
        let groups = (entitlements["com.apple.security.application-groups"] as? [String]) ?? []
        return Set(groups + ["group.com.abdelaziz.harfi"]).compactMap { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) }
    }()

    private static let keyGroups: [String] = {
        let list = (entitlements["keychain-access-groups"] as? [String]) ?? []
        return list.filter { $0 != "com.apple.token" }
            .flatMap { $0.hasSuffix("*") ? [String($0.dropLast()) + "harfi", $0] : [$0] }
    }()

    // MARK: القراءة والكتابة
    private static func write<T: Encodable>(_ value: T, _ name: String, keychain: Bool = true) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        for f in folders {
            try? data.write(to: f.appendingPathComponent("harfi-\(name).json"), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
        for g in keyGroups where keychain {
            let q = query(name, g)
            if SecItemUpdate(q as CFDictionary, [kSecValueData: data] as CFDictionary) == errSecItemNotFound {
                var add = q
                add[kSecValueData] = data
                add[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
                SecItemAdd(add as CFDictionary, nil)
            }
        }
    }

    private static func blobs(_ name: String) -> [Data] {
        var found = folders.compactMap { try? Data(contentsOf: $0.appendingPathComponent("harfi-\(name).json")) }
        for g in keyGroups {
            var q = query(name, g)
            q[kSecReturnData] = true
            q[kSecMatchLimit] = kSecMatchLimitOne
            var out: CFTypeRef?
            if SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data { found.append(d) }
        }
        return found
    }

    private static func query(_ name: String, _ group: String) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: "harfi", kSecAttrAccount: name, kSecAttrAccessGroup: group]
    }
}
