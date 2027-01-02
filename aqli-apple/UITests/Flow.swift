import XCTest

/// محادثة حقيقية بنموذج صغير داخل المحاكي
final class Flow: XCTestCase {
    let out = URL(fileURLWithPath: "/tmp/aqli-ui"), app = XCUIApplication()
    func snap(_ n: String) { try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true); try? XCUIScreen.main.screenshot().pngRepresentation.write(to: out.appendingPathComponent(n + ".png")) }
    func find(_ n: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", n)).firstMatch }
    func tap(_ n: String, wait: Double = 12) {
        let e = find(n)
        if e.waitForExistence(timeout: wait) { e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
        else { XCTFail("مفقود \(n)"); try? app.debugDescription.write(to: out.appendingPathComponent("missing-\(n).txt"), atomically: true, encoding: .utf8) }
    }
    func say(_ t: String) { let f = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "رسالتك")).firstMatch; _ = f.waitForExistence(timeout: 10); f.tap(); f.typeText(t); tap("أرسل") }
    func done(_ n: Int) -> Bool { // عدد أزرار «صحّح» يساوي عدد الأجوبة المكتملة
        for _ in 0..<80 { if app.buttons.matching(NSPredicate(format: "label == %@", "صحّح")).count >= n && !find("أوقف").exists { return true }; sleep(3) }; return false }
    func has(_ t: String) -> Bool { app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", t)).firstMatch.waitForExistence(timeout: 5) }

    func testFlow() {
        continueAfterFailure = true
        app.launch(); sleep(3); snap("u0-welcome"); tap("ابدأ"); sleep(1); snap("u1-start")
        XCTAssertTrue(find("عقلي، داخل جهازك، بلا إنترنت").waitForExistence(timeout: 1) || app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "داخل جهازك")).firstMatch.waitForExistence(timeout: 60), "لم يحمّل العقل")
        say("تذكر أن موعد التسليم يوم الخميس"); XCTAssertTrue(done(1), "لا جواب"); snap("u2-remember"); XCTAssertTrue(has("حفظت:"), "لم يحفظ")
        tap("صحّح"); sleep(1); let f = app.textViews.firstMatch.exists ? app.textViews.firstMatch : app.textFields["الصحيح هو…"]; f.tap(); f.typeText("جاوبني بكلمة واحدة"); snap("u3-fix"); tap("احفظ وأعد الجواب"); sleep(2)
        XCTAssertTrue(done(1), "لم يعد الجواب"); snap("u4-again")
        tap("محادثة جديدة"); say("اكتب قصة طويلة جدا عن البحر"); sleep(6); snap("u5-writing"); XCUIDevice.shared.press(.home); sleep(4); app.activate(); sleep(3); snap("u6-back")
        if find("أكمل الجواب").waitForExistence(timeout: 8) { tap("أكمل الجواب") } else { tap("أجب الآن") }; sleep(25); snap("u7-more"); if find("أوقف").exists { tap("أوقف") }; sleep(3)
        tap("أضف ملفاً أو مهارة"); sleep(1); snap("u8-plus"); tap("إغلاق")
        tap("الذاكرة"); sleep(1); snap("u9-memory"); XCTAssertTrue(has("موعد التسليم"), "ليست في الذاكرة")
        tap("تصحيحات"); sleep(1); XCTAssertTrue(has("جاوبني بكلمة"), "لا تصحيح")
        app.terminate(); app.launch(); sleep(5); tap("الذاكرة"); XCTAssertTrue(has("موعد التسليم"), "ضاعت بعد إعادة التشغيل")
        tap("المهارات"); sleep(1); let k = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "كاتب الأخبار")).firstMatch; XCTAssertTrue(k.waitForExistence(timeout: 5)); k.tap(); sleep(1); snap("v0-skill"); tap("استخدمها الآن"); sleep(1); snap("v1-skill-chat")
        tap("المحادثات السابقة"); sleep(1); snap("v2-chats"); tap("إغلاق")
        // بحث حقيقي
        tap("محادثة جديدة"); say("ابحث عن سعر الذهب اليوم"); sleep(14); snap("v3-search"); XCTAssertTrue(done(1), "لا جواب للبحث"); snap("v4-answer"); XCTAssertTrue(has("المصادر"), "لا مصادر")
    }
}
