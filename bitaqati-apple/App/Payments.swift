import AppIntents
import UIKit
import UserNotifications

/// يشغّله الآيفون لحظة الدفع من تطبيق الاختصارات (مشغّل المحفظة)
struct LogPaymentIntent: AppIntent {
    static var title: LocalizedStringResource = "سجّل عملية الدفع"
    static var description = IntentDescription("يسجل دفعة أبل باي ويسألك عن تصنيفها")
    static var openAppWhenRun = false
    static var authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    // اختيارية كلها: قيمة ناقصة من النظام لا توقف التسجيل
    @Parameter(title: "المبلغ Amount") var amount: String?
    @Parameter(title: "المتجر Merchant") var merchant: String?
    @Parameter(title: "البطاقة Card") var card: String?

    static var parameterSummary: some ParameterSummary {
        Summary("سجّل الدفعة") { \.$amount; \.$merchant; \.$card }
    }

    @MainActor func perform() async throws -> some IntentResult {
        let m = Parse.money(amount)
        Log.add("وصلت دفعة: مبلغ \(m == nil ? "ناقص" : "موجود")، متجر \((merchant ?? "").isEmpty ? "ناقص" : "موجود")، بطاقة \((card ?? "").isEmpty ? "ناقصة" : "موجودة")")
        if let t = Store.shared.receive(money: m, merchant: merchant ?? "", card: card ?? "", source: "pay") { await Notifier.ask(t) }
        return .result()
    }
}

/// للشراء من الإنترنت: يقرأ رسالة البنك التي يمررها مشغّل الرسائل
struct LogBankMessageIntent: AppIntent {
    static var title: LocalizedStringResource = "سجّل من رسالة البنك"
    static var description = IntentDescription("يستخرج المبلغ والمتجر والبطاقة من رسالة الشراء")
    static var openAppWhenRun = false
    static var authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    @Parameter(title: "الرسالة Message") var message: String?
    static var parameterSummary: some ParameterSummary { Summary("سجّل من \(\.$message)") }

    @MainActor func perform() async throws -> some IntentResult {
        UserDefaults.standard.set(Parse.shape(message ?? ""), forKey: "lastShape")
        guard let b = Parse.bank(message ?? "") else { Log.add("رسالة ليست عملية شراء"); return .result() }
        Log.add("وصلت رسالة شراء، المبلغ \(b.money == nil ? "غير مقروء" : "مقروء")")
        if let t = Store.shared.receive(money: b.money, merchant: b.merchant, card: b.last4 ?? "", source: "sms") { await Notifier.ask(t) }
        return .result()
    }
}

enum Notifier {
    private static var center: UNUserNotificationCenter { .current() }

    static func permission() async -> Bool { (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false }

    @MainActor static func ask(_ t: Txn, delay: TimeInterval? = nil) async {
        #if DEBUG
        let delay = delay ?? (ProcessInfo.processInfo.arguments.contains("-late") ? 6 : nil)
        #endif
        let s = Store.shared, c = UNMutableNotificationContent()
        let amount = t.fils > 0 ? "\(Fmt.money(t.fils)) درهم" : "مبلغاً لم يصل"
        c.title = "دفعت \(amount)" + (t.merchant.isEmpty ? "" : " في \(Fmt.iso(t.merchant))")
        var body = s.card(t.card).map { "بطاقة: \(Fmt.iso($0.name))" } ?? ""
        if let k = s.card(t.card), k.limit > 0 {
            let used = Store.sum(s.list(s.period(0), card: k.id)) * 100 / k.limit
            if used >= 80 { body += used >= 100 ? "، تجاوزت حدها الشهري (\(used)%)" : "، وصلت \(used)% من حدها" }
        }
        if t.fils == 0 { body += "\nاضغط لإدخال المبلغ" }
        else if let k = s.cat(t.cat) { body += "\nصنّفتها «\(k.name)». اضغط مطوّلاً للتغيير" }
        else { body += "\nاضغط مطوّلاً واختر التصنيف" }
        c.body = body; c.sound = .default; c.userInfo = ["txn": t.id.uuidString]; c.threadIdentifier = "pay"
        c.badge = NSNumber(value: s.pending.count)

        // أزرار مرتبة لهذه العملية: الأقرب أولاً
        let top = s.suggest(t).filter { $0.id != t.cat }.prefix(5)
        var acts = top.map { UNNotificationAction(identifier: "cat:" + $0.id.uuidString, title: $0.name, options: [], icon: UNNotificationActionIcon(systemImageName: $0.icon)) }
        acts.append(UNNotificationAction(identifier: "more", title: "كل التصنيفات", options: [.foreground]))
        let id = "pay-" + t.id.uuidString
        var all = await center.notificationCategories()
        let live = Set(await center.deliveredNotifications().map(\.request.content.categoryIdentifier))
        all = all.filter { live.contains($0.identifier) }
        all.insert(UNNotificationCategory(identifier: id, actions: acts, intentIdentifiers: []))
        center.setNotificationCategories(all)
        _ = await center.notificationCategories() // ننتظر تسجيل الأزرار قبل الإرسال
        c.categoryIdentifier = id
        do {
            try await center.add(UNNotificationRequest(identifier: id, content: c, trigger: delay.map { UNTimeIntervalNotificationTrigger(timeInterval: $0, repeats: false) }))
        } catch { Log.add("فشل التنبيه: \(error.localizedDescription)") }
    }

    /// تذكير مسائي واحد إن بقيت عمليات بلا تصنيف
    static func nightly(pending: Int, on: Bool) {
        center.setBadgeCount(pending)
        center.removePendingNotificationRequests(withIdentifiers: ["nightly"])
        guard on, pending > 0 else { return }
        let c = UNMutableNotificationContent()
        c.title = "باقي \(Fmt.ops(pending)) بلا تصنيف"; c.body = "صنّفها الآن حتى يطلع ملخص الشهر دقيقاً"; c.sound = .default
        center.add(UNNotificationRequest(identifier: "nightly", content: c, trigger: UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: 21), repeats: false)))
    }

    static func clear(_ id: UUID) { center.removeDeliveredNotifications(withIdentifiers: ["pay-" + id.uuidString]) }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ a: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }
    func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification, withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        done([.banner, .list, .sound])
    }
    func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse, withCompletionHandler done: @escaping () -> Void) {
        let act = r.actionIdentifier, raw = r.notification.request.content.userInfo["txn"] as? String
        Task { @MainActor in
            let s = Store.shared
            if act.hasPrefix("cat:"), let c = UUID(uuidString: String(act.dropFirst(4))), let id = raw.flatMap(UUID.init) { s.classify(id, c) }
            else if act != UNNotificationDismissActionIdentifier { s.picking = raw.flatMap(UUID.init) ?? s.pending.first?.id }
            done()
        }
    }
}
