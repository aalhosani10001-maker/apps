import XCTest

/// تجربة حقيقية لنافذة الملفات: يفتحها، يدخل مجلد التطبيق، يلمس فيديو، يضغط فتح، ويتأكد أن المحرر فُتح بالمقطع
final class FilesPickerTests: XCTestCase {
    private var dir: String { ProcessInfo.processInfo.environment["SHOT_DIR"] ?? "/tmp/laqta-uitest" }

    private func shot(_ name: String) {
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
    }

    private func tapIfExists(_ app: XCUIApplication, _ label: String, wait: TimeInterval = 4) -> Bool {
        let e = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", label)).firstMatch
        guard e.waitForExistence(timeout: wait) else { return false }
        e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        sleep(2)
        return true
    }

    func testPickTwoVideosFromFiles() throws {
        let app = XCUIApplication()
        app.launch()
        let files = app.buttons.matching(NSPredicate(format: "label CONTAINS 'من الملفات'")).firstMatch
        XCTAssertTrue(files.waitForExistence(timeout: 30), "زر من الملفات غير موجود")
        files.tap()
        sleep(4)
        shot("u1-picker")

        // الوصول إلى مجلد التطبيق: تصفح ← على هذا الجهاز ← لقطة
        _ = tapIfExists(app, "Browse")
        _ = tapIfExists(app, "Browse")
        _ = tapIfExists(app, "On My iPhone") || tapIfExists(app, "On My iPad")
        _ = tapIfExists(app, "لقطة") || tapIfExists(app, "Laqta")
        shot("u2-folder")

        // تحديد فيديوهين
        let all = app.descendants(matching: .any)
        let a = all.matching(NSPredicate(format: "label CONTAINS 'sample'")).firstMatch
        let found = a.waitForExistence(timeout: 15)
        try? app.debugDescription.write(toFile: "\(dir)/u-tree.txt", atomically: true, encoding: .utf8)
        XCTAssertTrue(found, "الفيديو التجريبي غير ظاهر في نافذة الملفات")
        a.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        sleep(1)
        let b = all.matching(NSPredicate(format: "label CONTAINS 'second'")).firstMatch
        if b.waitForExistence(timeout: 3) { b.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap(); sleep(1) }
        shot("u3-selected")

        // زر الفتح
        let open = app.buttons.matching(NSPredicate(format: "label IN %@", ["Open", "Done", "فتح", "تم"])).firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 8), "زر الفتح غير موجود")
        XCTAssertTrue(open.isEnabled, "زر الفتح غير مفعّل بعد التحديد")
        open.tap()

        // المحرر يفتح بالمقطع
        let export = app.buttons["تصدير"].firstMatch
        let ok = export.waitForExistence(timeout: 90)
        shot("u4-editor")
        XCTAssertTrue(ok, "المحرر لم يفتح بعد اختيار الملفات")
    }
}
