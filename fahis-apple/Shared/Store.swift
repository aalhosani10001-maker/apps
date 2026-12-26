import Foundation

/// ملف واحد للسجل، مع نسخة يومية
final class Store {
    static let shared = Store()
    let dir: URL
    private let q = DispatchQueue(label: "store")
    init() {
        let fm = FileManager.default
        #if os(macOS)
        dir = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("FahisMac", isDirectory: true)
        #else
        dir = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
        #endif
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
    }
    private var file: URL { dir.appendingPathComponent("fahis.json") }
    func load() -> String? { q.sync { try? String(contentsOf: file, encoding: .utf8) } }
    func save(_ s: String) {
        q.async {
            let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
            let day = self.dir.appendingPathComponent("backup-\(f.string(from: Date())).json"), fm = FileManager.default
            if !fm.fileExists(atPath: day.path), fm.fileExists(atPath: self.file.path) {
                try? fm.copyItem(at: self.file, to: day)
                let old = ((try? fm.contentsOfDirectory(atPath: self.dir.path)) ?? []).filter { $0.hasPrefix("backup-") }.sorted()
                old.dropLast(7).forEach { try? fm.removeItem(at: self.dir.appendingPathComponent($0)) }
            }
            try? Data(s.utf8).write(to: self.file, options: .atomic)
        }
    }
    static func quote(_ s: String) -> String {
        let d = (try? JSONSerialization.data(withJSONObject: [s])) ?? Data("[\"\"]".utf8)
        return String(String(decoding: d, as: UTF8.self).dropFirst().dropLast()).replacingOccurrences(of: "\u{2028}", with: "\\u2028").replacingOccurrences(of: "\u{2029}", with: "\\u2029")
    }
}
