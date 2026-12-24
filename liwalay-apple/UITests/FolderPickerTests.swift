import XCTest

/// تجربة حقيقية: المزيد ← مكان الحفظ ← نافذة الملفات ← مجلد ← فتح، ثم التأكد أن التطبيق اعتمد المجلد
final class FolderPickerTests: XCTestCase {
    private var dir: String { ProcessInfo.processInfo.environment["SHOT_DIR"] ?? "/tmp/liw-uitest" }
    private let svc = XCUIApplication(bundleIdentifier: "com.apple.DocumentManagerUICore.Service")
    private func shot(_ n: String) { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/\(n).png")) }
    private func el(_ a: XCUIApplication, _ l: String) -> XCUIElement { a.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", l)).firstMatch }
    @discardableResult private func tapEl(_ l: String, _ wait: TimeInterval = 20) -> Bool { let e = el(svc, l); guard e.waitForExistence(timeout: wait) else { return false }; e.tap(); sleep(2); return true }

    private func run(_ tag: String, folder: String?) {
        let app = XCUIApplication(); app.launchArguments = ["-js", "A.tab('more')"]; app.launch()
        let row = el(app.self, "مكان الحفظ التلقائي")
        XCTAssertTrue(row.waitForExistence(timeout: 90), "زر مكان الحفظ غير موجود"); sleep(2); row.tap()
        XCTAssertTrue(el(svc, "Browse").waitForExistence(timeout: 60), "نافذة الملفات لم تظهر"); sleep(2)
        tapEl("Browse"); tapEl("Browse", 3)
        XCTAssertTrue(tapEl("On My"), "على الآيفون غير موجود"); 
        if let f = folder { XCTAssertTrue(tapEl(f), "المجلد غير موجود") }
        shot("\(tag)-1-before"); try? svc.debugDescription.write(toFile: "\(dir)/\(tag)-tree.txt", atomically: true, encoding: .utf8)
        let open = svc.buttons.matching(NSPredicate(format: "label IN %@", ["Open", "فتح"])).firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 10), "زر الفتح غير موجود"); XCTAssertTrue(open.isEnabled, "زر الفتح معطل")
        open.tap(); sleep(3); shot("\(tag)-2-after3s")
        let ok = el(app, "كل تعديل يُحفظ في").waitForExistence(timeout: 40)
        shot("\(tag)-3-end"); XCTAssertTrue(ok, "التطبيق لم يعتمد المجلد")
    }
    func test1Subfolder() { run("sub", folder: "debts-backup") }
    func test2Root() { run("root", folder: nil) }
}
