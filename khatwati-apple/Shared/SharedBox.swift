import Foundation
import Security

/// ما يتبادله التطبيق والودجت: الهدف والوزن وآخر قراءة، وتقرير الودجت عن نفسه.
/// بعد التوقيع الخارجي تتغير المعرّفات، لذلك نقرأ المسموح من ملف التوقيع ونجرّب كل القنوات.
struct SharedInfo: Codable {
    var goal = 10_000
    var weight = 80
    var snapshot: Snapshot?
    var health: Bool?
    var savedAt = Date.distantPast
}

struct WidgetReport: Codable {
    var date: Date
    var text: String
}

enum SharedBox {
    static func save(_ info: SharedInfo) { write(info, "info") }
    static func load() -> SharedInfo? { read("info", newest: \.savedAt) }
    static func save(_ report: WidgetReport) { write(report, "report") }
    static func report() -> WidgetReport? { read("report", newest: \.date) }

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

    /// هل يسمح ملف التوقيع بالصحة؟ لا ملف = غير معروف
    static var healthInProfile: String {
        entitlements.isEmpty ? "غير معروف" : entitlements["com.apple.developer.healthkit"] as? Bool == true ? "مسموح" : "غير مسموح"
    }

    private static let folders: [URL] = {
        let groups = (entitlements["com.apple.security.application-groups"] as? [String]) ?? []
        return Set(groups + ["group.com.abdelaziz.khatwati"]).compactMap { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) }
    }()

    private static let keyGroups: [String] = {
        let list = (entitlements["keychain-access-groups"] as? [String]) ?? []
        return list.filter { $0 != "com.apple.token" }
            .flatMap { $0.hasSuffix("*") ? [String($0.dropLast()) + "khatwati", $0] : [$0] }
    }()

    // MARK: القراءة والكتابة
    private static func write<T: Encodable>(_ value: T, _ name: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        for f in folders {
            try? data.write(to: f.appendingPathComponent("khatwati-\(name).json"), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
        for g in keyGroups {
            let q = query(name, g)
            if SecItemUpdate(q as CFDictionary, [kSecValueData: data] as CFDictionary) == errSecItemNotFound {
                var add = q
                add[kSecValueData] = data
                add[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
                SecItemAdd(add as CFDictionary, nil)
            }
        }
    }

    private static func read<T: Decodable>(_ name: String, newest: (T) -> Date) -> T? {
        var found = folders.compactMap { try? Data(contentsOf: $0.appendingPathComponent("khatwati-\(name).json")) }
        for g in keyGroups {
            var q = query(name, g)
            q[kSecReturnData] = true
            q[kSecMatchLimit] = kSecMatchLimitOne
            var out: CFTypeRef?
            if SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data { found.append(d) }
        }
        return found.compactMap { try? JSONDecoder().decode(T.self, from: $0) }.max { newest($0) < newest($1) }
    }

    private static func query(_ name: String, _ group: String) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: "khatwati", kSecAttrAccount: name, kSecAttrAccessGroup: group]
    }
}
