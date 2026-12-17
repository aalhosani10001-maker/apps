import XCTest

/// تجربة حقيقية لنافذة الملفات: يفتحها، يدخل مجلد التطبيق، يلمس فيديوهين، يضغط فتح، ويتأكد أن المحرر فُتح
/// نافذة الملفات تعمل في عملية نظام منفصلة، فنبحث فيها مباشرة، وإن تعذّر نلمس بالإحداثيات
final class FilesPickerTests: XCTestCase {
    private var dir: String { ProcessInfo.processInfo.environment["SHOT_DIR"] ?? "/tmp/laqta-uitest" }
    private let services = ["com.apple.DocumentManagerUICore.Service", "com.apple.DocumentsApp", "com.apple.DocumentManager.Service"]

    private func shot(_ name: String) {
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
    }

    private func pickerApps(_ tag: String) -> [XCUIApplication] {
        var out: [XCUIApplication] = []
        for (i, b) in services.enumerated() {
            let a = XCUIApplication(bundleIdentifier: b)
            if a.state == .runningForeground || a.state == .runningBackground {
                out.append(a)
                try? a.debugDescription.write(toFile: "\(dir)/u-svc\(i)-\(tag).txt", atomically: true, encoding: .utf8)
            }
        }
        return out
    }

    /// يلمس عنصراً بالاسم داخل نافذة الملفات، أو نقطة احتياطية بالإحداثيات
    private func tap(_ app: XCUIApplication, _ preds: [String], fallback: CGPoint?, tag: String) -> Bool {
        for p in pickerApps(tag) + [app] {
            for s in preds {
                let e = p.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", s)).firstMatch
                if e.waitForExistence(timeout: 2) {
                    e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
                    sleep(2); return true
                }
            }
        }
        guard let pt = fallback else { return false }
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: pt.x, dy: pt.y)).tap()
        sleep(2); return true
    }

    func testPickTwoVideosFromFiles() throws {
        let app = XCUIApplication()
        app.launch()
        let files = app.buttons.matching(NSPredicate(format: "label CONTAINS 'من الملفات'")).firstMatch
        XCTAssertTrue(files.waitForExistence(timeout: 30), "زر من الملفات غير موجود")
        files.tap()
        let svc = XCUIApplication(bundleIdentifier: "com.apple.DocumentManagerUICore.Service")
        func dump(_ t: String) { try? svc.debugDescription.write(toFile: "\(dir)/u-tree-\(t).txt", atomically: true, encoding: .utf8) }
        func el(_ label: String) -> XCUIElement {
            svc.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", label)).firstMatch
        }
        func tapEl(_ label: String, _ wait: TimeInterval = 15) -> Bool {
            let e = el(label)
            guard e.waitForExistence(timeout: wait) else { return false }
            e.tap(); sleep(2); return true
        }
        XCTAssertTrue(el("Browse").waitForExistence(timeout: 40), "نافذة الملفات لم تظهر")
        shot("u1-picker")
        _ = tapEl("Browse"); _ = tapEl("Browse", 3)
        dump("1"); shot("u2-browse")
        XCTAssertTrue(tapEl("On My"), "مكان على الآيفون غير موجود")
        dump("2")
        XCTAssertTrue(tapEl("لقطة"), "مجلد لقطة غير موجود")
        dump("3"); shot("u3-folder")
        XCTAssertTrue(tapEl("sample"), "الفيديو الأول غير موجود")
        XCTAssertTrue(tapEl("second"), "الفيديو الثاني غير موجود")
        dump("4"); shot("u4-selected")
        let open = svc.buttons.matching(NSPredicate(format: "label IN %@ OR identifier CONTAINS 'Open' OR identifier CONTAINS 'Done'", ["Open", "Done", "فتح", "تم"])).firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 10), "زر الفتح غير موجود")
        XCTAssertTrue(open.isEnabled, "زر الفتح غير مفعّل بعد التحديد")
        open.tap()
        let ok = app.buttons["تصدير"].firstMatch.waitForExistence(timeout: 90)
        shot("u5-editor")
        XCTAssertTrue(ok, "المحرر لم يفتح بعد اختيار الملفات")
    }
}
