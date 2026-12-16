import XCTest

/// يربط الصحة فعلياً في المحاكي ببيانات تجريبية، ثم يتصفح الشاشات ويسجل وزناً وتمريناً
final class HealthFlow: XCTestCase {
    let out = URL(fileURLWithPath: "/tmp/khatwati-ui")
    let app = XCUIApplication()

    func snap(_ n: String) {
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: out.appendingPathComponent(n + ".png"))
    }

    func tap(_ name: String, wait: Double = 12) {
        let e = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", name)).firstMatch
        if e.waitForExistence(timeout: wait) { e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
        else { try? app.debugDescription.write(to: out.appendingPathComponent("missing-\(name).txt"), atomically: true, encoding: .utf8) }
    }

    func testFlow() {
        continueAfterFailure = true
        app.launchArguments = ["-seedHealth"]
        app.launch()
        let sb = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        if sb.buttons["Allow"].waitForExistence(timeout: 25) { sb.buttons["Allow"].tap() }
        sleep(6); snap("h0-first")
        app.swipeUp(); sleep(1)
        sleep(20)
        tap("ربط الصحة")
        sleep(20); snap("h1-sheet"); try? app.debugDescription.write(to: out.appendingPathComponent("sheet.txt"), atomically: true, encoding: .utf8)
        tap("Turn On All", wait: 30); sleep(2)
        tap("Allow"); sleep(25)
        snap("h2-connected")
        tap("تمام", wait: 4); sleep(2)
        app.swipeDown(); sleep(2); snap("h3-today")
        tap("السجل"); sleep(3); tap("شهر"); sleep(3); snap("h4-month")
        tap("الوزن"); sleep(2); snap("h5-weight")
        tap("أضف وزناً"); sleep(3); app.typeText("81.5"); sleep(1); tap("حفظ"); sleep(4)
        tap("تمام", wait: 3); sleep(1); snap("h6-weight-added")
        tap("التمارين"); sleep(2); tap("تمارين القوة"); sleep(75); snap("h7-live")
        tap("إنهاء"); sleep(2); snap("h8-ending"); tap("إنهاء وحفظ"); sleep(5)
        tap("تمام", wait: 4); sleep(1); snap("h9-workouts")
        app.terminate(); sleep(2)
        app.launchArguments = []; app.launch(); sleep(12)
        tap("تمام", wait: 2)
        tap("التحديات"); sleep(2); snap("h10-relaunch")
    }
}
