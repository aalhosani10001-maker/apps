import AppIntents
import UniformTypeIdentifiers

/// إجراء في تطبيق الاختصارات: يعطي ملف النسخة ليُحفظ في السحابة كل يوم
struct BackupIntent: AppIntent {
    static let title: LocalizedStringResource = "نسخة من مخ عقلي"
    static let description = IntentDescription("ملف فيه كل ما تعلمه عقلي، لتحفظه في السحابة.")
    static let openAppWhenRun = false
    func perform() async throws -> some IntentResult & ReturnsValue<IntentFile> {
        guard let u = AppModel.fromDisk(), let d = try? Data(contentsOf: u) else { throw Fail("لا توجد ذاكرة بعد") }
        UserDefaults.standard.set(Date(), forKey: "outAt")
        return .result(value: IntentFile(data: d, filename: u.lastPathComponent, type: .json))
    }
}
