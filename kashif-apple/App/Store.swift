import Foundation

/// ملف البيانات في مجلد التطبيق
final class Store {
    static let shared = Store()
    let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    private var file: URL { docs.appendingPathComponent("kashif.json") }
    private let queue = DispatchQueue(label: "store")
    func load() -> String? { queue.sync { (try? String(contentsOf: file, encoding: .utf8)).flatMap { $0.isEmpty ? nil : $0 } } }
    func save(_ json: String, _ done: @escaping (Error?) -> Void) {
        queue.async { do { try Data(json.utf8).write(to: self.file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]); done(nil) } catch { done(error) } }
    }
    func keepDamaged() { try? FileManager.default.copyItem(at: file, to: docs.appendingPathComponent("kashif-damaged-\(Int(Date().timeIntervalSince1970)).json")) }
}
