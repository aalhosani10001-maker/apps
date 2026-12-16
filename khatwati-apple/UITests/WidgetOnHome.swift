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

    /// بحث في لقطة واحدة من الشجرة ونقر بالإحداثيات: لا يفشل إن تحركت العناصر
    func find(_ match: (XCUIElementSnapshot) -> Bool) -> CGRect? {
        guard let root = try? sb.snapshot() else { return nil }
        var hit: CGRect?, stack: [XCUIElementSnapshot] = [root]
        while let n = stack.popLast() {
            if n.frame.width > 4, n.frame.height > 4, match(n) { hit = n.frame }
            stack.append(contentsOf: n.children)
        }
        return hit
    }

    @discardableResult
    func tap(wait: Double = 20, _ match: (XCUIElementSnapshot) -> Bool) -> Bool {
        let end = Date().addingTimeInterval(wait)
        repeat {
            if let f = find(match) {
                sb.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: f.midX, dy: f.midY)).tap()
                return true
            }
            sleep(1)
        } while Date() < end
        return false
    }

    func testAdd() {
        XCUIApplication().launch()
        tap { $0.label == "Allow" && $0.elementType == .button }
        sleep(6); snap("w0-app")
        XCUIDevice.shared.press(.home); sleep(3)
        sb.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.62)).press(forDuration: 3)
        sleep(3)
        tap { $0.label == "Edit" && $0.elementType == .button }
        sleep(4); snap("w1-menu"); dump("w1-menu")
        tap { $0.label == "Add Widget" }
        sleep(8); snap("w2-gallery"); dump("w2-gallery")
        if tap({ $0.elementType == .searchField }) { sleep(3); sb.typeText("خطواتي"); sleep(6) }
        snap("w3-search"); dump("w3-search")
        tap { $0.label.contains("خطواتي") && $0.frame.minY > 110 && $0.frame.height < 260 && $0.elementType != .key && $0.elementType != .searchField && $0.elementType != .icon }
        sleep(6); sb.swipeLeft(); sleep(3); snap("w4-sizes"); dump("w4-sizes")
        tap { $0.label.contains("Add Widget") && $0.elementType == .button && $0.frame.minY > 400 }
        sleep(5); snap("w5-added")
        tap { $0.label == "Done" && $0.elementType == .button }
        sleep(20); snap("w6-home"); dump("w6-home")
        sleep(20); snap("w7-home-later")
    }
}
