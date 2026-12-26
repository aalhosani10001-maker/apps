import XCTest

/// يكتب فعلياً بالكيبورد داخل المحاكي: لمس، ضغطة طويلة، سحب، لوحات، ثم الكيبورد الحقيقي من النظام
final class Flow: XCTestCase {
    let app = XCUIApplication()
    func snap(_ n: String) {
        let d = "/tmp/harfi-ui"
        try? FileManager.default.createDirectory(atPath: d, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(d)/\(n).png"))
    }
    func note(_ s: String) {
        let p = "/tmp/harfi-ui/notes.txt"
        let old = (try? String(contentsOfFile: p, encoding: .utf8)) ?? ""
        try? (old + s + "\n").write(toFile: p, atomically: true, encoding: .utf8)
    }
    func at(_ id: String) -> XCUICoordinate {
        let e = app.descendants(matching: .any)["k_" + id].firstMatch
        XCTAssertTrue(e.waitForExistence(timeout: 8), id)
        return e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
    }
    func type(_ s: String) { s.forEach { at(String($0)).tap() } }
    var value: String { app.textViews["try"].value as? String ?? "" }

    func test1InApp() throws {
        snap("00")
        app.launchArguments = ["-type"]
        app.launch()
        sleep(4)
        snap("c1-open")
        type("مرحبا")
        snap("c2-word")
        type(" لاكن")
        snap("c3-fix")
        at(" ").tap()
        note("بعد التصحيح: \(value)")
        DispatchQueue.global().asyncAfter(deadline: .now() + 1.6) { self.snap("c3b-hold") }
        at("ا").press(forDuration: 2.2)
        note("بعد ضغطة طويلة على الألف: \(value)")
        at("ح").press(forDuration: 1.0)
        note("بعد الضغطة الطويلة على ح: \(value)")
        at("ا").press(forDuration: 1.2, thenDragTo: at("ي"), withVelocity: .slow, thenHoldForDuration: 0.6)
        note("بعد سحب خيارات الألف: \(value)")
        at(" ").tap()
        at("ش").press(forDuration: 0.02, thenDragTo: at("ا"), withVelocity: .fast, thenHoldForDuration: 0.0)
        note("بعد السحب من الشين للألف: \(value)")
        snap("c4-glide")
        at("lang").tap()
        sleep(1)
        snap("c5-en")
        type("hello")
        snap("c6-en-word")
        at("mode").tap(); sleep(1); snap("c7-symbols")
        at("mode").tap()
        app.buttons["tools"].firstMatch.tap(); sleep(1); snap("d1-tools")
        app.buttons["tool1"].firstMatch.tap(); sleep(1); snap("d2-replies")
        app.buttons["panelBack"].firstMatch.tap()
        app.buttons["tools"].firstMatch.tap(); app.buttons["tool3"].firstMatch.tap(); sleep(1); snap("d3-style")
        app.buttons["panelBack"].firstMatch.tap()
        app.buttons["tools"].firstMatch.tap(); app.buttons["tool4"].firstMatch.tap(); sleep(1); snap("d4-edit")
        app.buttons["panelBack"].firstMatch.tap()
        app.buttons["tools"].firstMatch.tap(); app.buttons["tool8"].firstMatch.tap(); sleep(1); snap("d5-quick")
        app.buttons["panelBack"].firstMatch.tap()
        at("emoji").tap(); sleep(2); snap("d6-emoji")
        app.buttons["بحث"].firstMatch.tap(); sleep(1)
        type("car"); sleep(1); snap("d7-search")
        XCUIDevice.shared.orientation = .landscapeLeft; sleep(3); snap("d8-land")
        XCUIDevice.shared.orientation = .portrait; sleep(1)
    }

    func test2Real() throws {
        app.launchArguments = ["-real"]
        app.launch()
        sleep(6)
        snap("e1-real")
        for _ in 0..<4 where !app.descendants(matching: .any)["k_space"].firstMatch.exists && !app.descendants(matching: .any)["k_ "].firstMatch.exists {
            let g = app.buttons["Next keyboard"].firstMatch
            if g.exists { g.tap(); sleep(2) }
        }
        snap("e2-real")
        note("الكيبورد الحقيقي ظاهر: \(app.descendants(matching: .any)["k_ "].firstMatch.exists)")
        type("لاكن")
        at(" ").tap()
        sleep(1)
        note("نص الكيبورد الحقيقي: \(app.textFields["real"].value as? String ?? app.textViews["real"].value as? String ?? "؟")")
        snap("e3-real-typed")
    }
}
