import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var store: ProjectStore
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false
    @State private var report = ""
    @State private var size: Int64 = 0

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: "الإعدادات") { dismiss() }
            Form {
                Section("حول التطبيق") {
                    row("الإصدار", Diag.shared.appVersion)
                    row("المشاريع", "\(store.projects.count)")
                    row("المساحة المستخدمة", sizeText(Double(size) / 1_048_576))
                }
                Section {
                    Button(copied ? "تم النسخ ✓" : "نسخ سجل التشخيص") {
                        Platform.copy(report)
                        copied = true
                    }
                    Button("مسح الملفات المؤقتة") { clearTemp() }
                    Text(report).font(.system(size: 10, design: .monospaced)).foregroundStyle(Theme.text2)
                        .lineLimit(14).ltr().frame(maxWidth: .infinity, alignment: .leading)
                } header: {
                    Text("سجل التشخيص")
                } footer: {
                    Text("عند أي مشكلة انسخ السجل وأرسله كما هو.")
                }
            }
        }
        .onAppear {
            report = Diag.shared.report()
            size = store.totalSize()
        }
        .rtl()
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack { Text(k); Spacer(); Text(v).foregroundStyle(Theme.text2) }
    }

    private func clearTemp() {
        let fm = FileManager.default
        let tmp = fm.temporaryDirectory
        for u in (try? fm.contentsOfDirectory(at: tmp, includingPropertiesForKeys: nil)) ?? [] {
            try? fm.removeItem(at: u)
        }
        Diag.shared.log("مسح الملفات المؤقتة")
    }
}
