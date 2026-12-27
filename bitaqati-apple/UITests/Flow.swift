import XCTest

final class Flow: XCTestCase {
    let out = URL(fileURLWithPath: "/tmp/bitaqati-ui"), app = XCUIApplication()
    let sb = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    func snap(_ n: String) {
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: out.appendingPathComponent(n + ".png"))
    }
    func tap(_ n: String, in a: XCUIApplication? = nil, wait: Double = 10) {
        let e = (a ?? app).descendants(matching: .any).matching(NSPredicate(format: "label == %@", n)).firstMatch
        if e.waitForExistence(timeout: wait) { e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
        else { XCTFail("مفقود \(n)"); try? (a ?? app).debugDescription.write(to: out.appendingPathComponent("missing-\(n).txt"), atomically: true, encoding: .utf8) }
    }
    func pay(_ args: [String]) { app.launchArguments = args; app.launch(); sleep(3) }

    func testFlow() {
        continueAfterFailure = true
        app.launch(); sleep(4); snap("c0-welcome")
        tap("ابدأ الربط")
        if sb.buttons["Allow"].waitForExistence(timeout: 8) { sb.buttons["Allow"].tap() }
        sleep(2); snap("c1-guide"); tap("تم"); sleep(2); snap("c2-empty")
        // دفعة حقيقية المسار: نفس دالة الاختصار
        pay(["-late", "-pay", "AED 25.50|Carrefour City|Visa Gold"]); XCUIDevice.shared.press(.home)
        let n = sb.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Carrefour")).firstMatch
        let seen = n.waitForExistence(timeout: 15); snap("c3-banner")
        try? sb.debugDescription.write(to: out.appendingPathComponent("springboard.txt"), atomically: true, encoding: .utf8)
        if seen {
            sb.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).press(forDuration: 1.8); sleep(2); snap("c4-actions")
            tap("بقالة", in: sb); sleep(3)
        } else { XCTFail("لم يظهر التنبيه") }
        app.activate(); sleep(2); snap("c5-after")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "بقالة")).firstMatch.waitForExistence(timeout: 5), "لم يُحفظ التصنيف")
        // رسالة البنك لنفس العملية لا تكررها، ثم دفعة ناقصة المبلغ
        pay(["-sms", "Purchase of AED 25.50 with Card ending 1234 at CARREFOUR CITY, DUBAI. Avl limit AED 900.00"]); snap("c6-no-duplicate")
        pay(["-pay", "||Visa Gold"]); sleep(6)
        tap("العمليات"); sleep(2); snap("c7-list")
        tap("البطاقات"); sleep(1); tap("صنّف", wait: 4); sleep(2); snap("c8-pick")
        app.textFields.firstMatch.tap(); app.typeText("12.5"); tap("دكان"); sleep(2); snap("c9-home")
        // حذف الذاكرة المؤقتة: تبقى بعد إعادة التشغيل
        app.terminate(); pay([]); snap("d0-relaunch")
        tap("الإعدادات"); sleep(1); app.swipeUp(); app.swipeUp(); sleep(1); snap("d1-settings")
    }
}
