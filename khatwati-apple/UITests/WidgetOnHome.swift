import XCTest

/// يضيف الودجت للشاشة الرئيسية في المحاكي ويصوّره (للتأكد أنه يتجاوز الشكل المؤقت)
final class WidgetOnHome: XCTestCase {
    let sb = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    let out = URL(fileURLWithPath: "/tmp/khatwati-ui")

    func snap(_ name: String) {
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: out.appendingPathComponent(name + ".png"))
    }

    func dump(_ name: String) {
        try? sb.debugDescription.write(to: out.appendingPathComponent(name + ".txt"), atomically: true, encoding: .utf8)
    }

    @discardableResult
    func tap(_ labels: [String], wait: Double = 12) -> Bool {
        let any = sb.descendants(matching: .any).matching(NSPredicate(format: "label IN %@ AND (elementType == 9 OR elementType == 56 OR elementType == 48)", labels))
        guard any.firstMatch.waitForExistence(timeout: wait) else { return false }
        let hit = any.allElementsBoundByIndex.last { $0.isHittable } ?? any.firstMatch
        hit.tap()
        return true
    }

    func testAdd() {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launch()
        tap(["Allow"], wait: 15)
        sleep(6); snap("w0-app")
        XCUIDevice.shared.press(.home); sleep(3)
        sb.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.62)).press(forDuration: 3)
        sleep(3); snap("w1-edit")
        tap(["Edit"]); sleep(2)
        tap(["Add Widget"]); sleep(6); snap("w2-gallery")
        let search = sb.searchFields.firstMatch
        if search.waitForExistence(timeout: 15) { search.tap(); sleep(2); search.typeText("خطواتي"); sleep(5) }
        snap("w3-search"); dump("w3-search")
        let cell = sb.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@ AND elementType != 49 AND elementType != 45", "خطواتي"))
        if let c = cell.allElementsBoundByIndex.last(where: { $0.isHittable && $0.frame.height < 400 && $0.frame.minY > 120 }) { c.tap() }
        sleep(5); sb.swipeLeft(); sleep(3); snap("w4-sizes"); dump("w4-sizes")
        tap(["Add Widget", " Add Widget"]); sleep(4)
        tap(["Done"]); sleep(3)
        XCUIDevice.shared.press(.home)
        sleep(15); snap("w5-home"); dump("w5-home")
        sleep(25); snap("w6-home-later")
    }
}
