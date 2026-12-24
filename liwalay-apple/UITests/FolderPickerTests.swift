import XCTest

/// تجربة حقيقية لنافذة اختيار المجلد: يفتحها، يدخل مجلداً، ويضغط زر الفتح. النتيجة تُقرأ من trace-all.txt والمجلد نفسه
final class FolderPickerTests: XCTestCase {
    private var dir: String { ProcessInfo.processInfo.environment["SHOT_DIR"] ?? "/tmp" }
    private let svc = XCUIApplication(bundleIdentifier: "com.apple.DocumentManagerUICore.Service")
    private func shot(_ n: String) { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/\(n).png")) }
    private func tapAny(_ qs: [XCUIElementQuery], _ l: String, _ tries: Int = 6) -> Bool {
        for _ in 0..<tries { for q in qs { let e = q.matching(NSPredicate(format: "label BEGINSWITH %@", l)).firstMatch; if e.exists { e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)).tap(); sleep(3); return true } }; sleep(2) }
        return false
    }
    private func run(_ tag: String, folder: String?, old: Bool) {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["LIW_JS": "A.tab('more');setTimeout(function(){native('pickFolder')},1500);1", "LIW_OLD": old ? "1" : "0"]
        app.launch(); sleep(25); shot("\(tag)-0-picker")
        let q = [svc.buttons, svc.cells, svc.staticTexts]
        _ = tapAny(q, "Browse"); _ = tapAny(q, "Browse", 1); shot("\(tag)-1-browse")
        if !tapAny([svc.cells, svc.staticTexts, svc.buttons], "On My") { shot("\(tag)-1b") }
        if let f = folder { XCTAssertTrue(tapAny([svc.cells, svc.staticTexts], f), "المجلد غير موجود") }
        shot("\(tag)-2-before")
        XCTAssertTrue(tapAny([svc.buttons], "Open"), "زر الفتح غير موجود"); shot("\(tag)-3-after")
        sleep(10); shot("\(tag)-4-end"); app.terminate()
    }
    func test1NewSub() { run("a-new-sub", folder: "debts-new", old: false) }
    func test2OldSub() { run("b-old-sub", folder: "debts-old", old: true) }
    func test3NewRoot() { run("c-new-root", folder: nil, old: false) }
}
