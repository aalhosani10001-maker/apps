import SwiftUI

/// يراقب فتح التطبيق: إذا انهار قبل أن يستقر، تفتح المرة التالية شاشة إنقاذ فيها السبب
enum Launch {
    static let file = URL.documentsDirectory.appending(path: "crash.txt")
    private(set) static var rescue = false
    private(set) static var crash = ""
    private static let key = "opening"
    static var version: String { (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "" }

    static func begin() {
        let d = UserDefaults.standard
        crash = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
        let failed = d.integer(forKey: key)
        rescue = failed >= 2 || (failed >= 1 && !crash.isEmpty)
        d.set(failed + 1, forKey: key)
        d.synchronize()
        hf_guard(file.path, version)
    }
    /// بقي مفتوحاً: الفتح سليم
    static func settled() { UserDefaults.standard.set(0, forKey: key) }
    static func clear() {
        settled()
        if !crash.isEmpty { UserDefaults.standard.set(crash, forKey: "lastCrash") }
        try? FileManager.default.removeItem(at: file)
    }
}

/// لا تلمس الإعدادات ولا محرك الكتابة، حتى تفتح مهما كان العطل
struct RescueView: View {
    let open: () -> Void
    @State private var copied = false
    private var text: String {
        "حرفي \(Launch.version)، نظام \(UIDevice.current.systemVersion)\n" + (Launch.crash.isEmpty ? "لم يُسجل سبب" : Launch.crash)
            + "\n" + (UserDefaults.standard.string(forKey: "lastCrash") ?? "")
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("التطبيق انغلق عند الفتح").font(.title2.bold())
            Text("انسخ السبب وأرسله في المحادثة. اختصاراتك محفوظة.").foregroundStyle(.secondary)
            Button { UIPasteboard.general.string = text; copied = true } label: {
                Text(copied ? "نُسخ" : "نسخ السبب").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 14)
                    .foregroundStyle(Color(uiColor: .systemBackground)).background(Color.primary, in: .rect(cornerRadius: 14))
            }
            Button { Launch.clear(); open() } label: { Text("المحاولة مرة أخرى").frame(maxWidth: .infinity).padding(.vertical, 10) }
            ScrollView { Text(text).font(.caption2.monospaced()).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).environment(\.layoutDirection, .leftToRight) }
        }
        .padding(22).tint(.primary)
    }
}
