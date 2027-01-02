import SwiftUI
import UserNotifications

/// تنبيهات المتابعات: تُضبط كلها من جديد مع كل تغيير
enum Remind {
    static func ask() { UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in } }
    static func date(_ t: Todo) -> Date? {
        guard let d = t.due else { return nil }
        return t.timed ? d : Calendar(identifier: .gregorian).date(bySettingHour: 9, minute: 0, second: 0, of: d)
    }
    static func sync(_ all: [Todo]) {
        let c = UNUserNotificationCenter.current(); c.removeAllPendingNotificationRequests()
        let next = all.filter { !$0.done }.compactMap { t in date(t).map { (t, $0) } }.filter { $0.1 > Date() }.sorted { $0.1 < $1.1 }.prefix(60)
        for (t, d) in next {
            let n = UNMutableNotificationContent(); n.title = t.text; n.body = t.who.isEmpty ? "متابعة من عقلي" : "مع: \(t.who)"; n.sound = .default; n.interruptionLevel = .timeSensitive
            let when = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: d)
            c.add(UNNotificationRequest(identifier: t.id.uuidString, content: n, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
        }
    }
}
/// يظهر التنبيه حتى والتطبيق مفتوح
final class Notices: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Notices()
    func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification) async -> UNNotificationPresentationOptions { [.banner, .sound, .list] }
    func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse) async { await MainActor.run { AppModel.shared.tab = 1 } }
}

struct TodosView: View {
    @EnvironmentObject private var app: AppModel
    @State private var edit: Todo?
    private var groups: [(String, [Todo])] {
        let cal = Calendar(identifier: .gregorian), now = Date(), day = cal.startOfDay(for: now), tomorrow = day.addingTimeInterval(86400), week = day.addingTimeInterval(7 * 86400)
        let open = app.mind.todos.filter { !$0.done }.sorted { ($0.due ?? .distantFuture, $0.at) < ($1.due ?? .distantFuture, $1.at) }
        func late(_ t: Todo) -> Bool { t.due.map { t.timed ? $0 < now : $0 < day } ?? false }
        let g: [(String, [Todo])] = [
            ("متأخرة", open.filter(late)), ("اليوم", open.filter { !late($0) && $0.due != nil && $0.due! < tomorrow }),
            ("هذا الأسبوع", open.filter { $0.due != nil && $0.due! >= tomorrow && $0.due! < week }), ("لاحقاً", open.filter { $0.due != nil && $0.due! >= week }),
            ("بلا موعد", open.filter { $0.due == nil }), ("أُنجزت", Array(app.mind.todos.filter(\.done).suffix(15).reversed()))]
        return g.filter { !$0.1.isEmpty }
    }
    var body: some View {
        Screen(title: "المتابعات") { IconButton(icon: "plus", label: "أضف متابعة", on: true) { edit = Todo(text: "") } } content: {
            if app.mind.todos.isEmpty { Empty(icon: "checklist", title: "لا متابعات", text: "قل له «ذكرني أتصل بأحمد بكرة الساعة 5»، أو الصق إيميلاً ثم اضغط «سجّل المتابعات».") }
            else { MainButton(title: "موجز اليوم", icon: "sun.max", quiet: true) { app.newChat(); app.tab = 0; app.send("شو عندي اليوم؟") } }
            ForEach(groups, id: \.0) { g, list in
                Text(g).font(.title3.bold()).foregroundStyle(g == "متأخرة" ? Color.accent : .ink).padding(.top, 8).accessibilityAddTraits(.isHeader)
                VStack(spacing: 0) {
                    ForEach(Array(list.enumerated()), id: \.element.id) { i, t in
                        if i > 0 { Divider().overlay(Color.line) }
                        HStack(spacing: 6) {
                            Button { app.toggle(t) } label: { Image(systemName: t.done ? "checkmark.circle.fill" : "circle").font(.title2).foregroundStyle(t.done ? Color.good : .soft).frame(width: 44, height: 44) }.buttonStyle(.plain).accessibilityLabel(t.done ? "أعدها" : "أنجزتها")
                            Button { edit = t } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(t.text).strikethrough(t.done).foregroundStyle(t.done ? Color.soft : .ink).multilineTextAlignment(.leading)
                                    let sub = [t.who, Ask.when(t)].filter { !$0.isEmpty }.joined(separator: "، ")
                                    if !sub.isEmpty { Text(sub).font(.footnote).foregroundStyle(Color.soft) }
                                }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }.padding(.vertical, 8)
                    }
                }.padding(.horizontal, 8).background(Color.card, in: .rect(cornerRadius: 18))
            }
        }
        .sheet(item: $edit) { TodoSheet(t: $0).environmentObject(app).arabicScreen() }
    }
}

struct TodoSheet: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss
    @State var t: Todo
    var body: some View {
        let old = app.mind.todos.contains { $0.id == t.id }
        Sheet(title: old ? "متابعة" : "متابعة جديدة") {
            Field(title: "ما المطلوب", hint: "إرسال أسماء فريق التغطية", text: $t.text, lines: 2...5)
            Field(title: "مع من", hint: "اختياري", text: $t.who)
            VStack(spacing: 8) {
                Toggle("لها موعد", isOn: Binding(get: { t.due != nil }, set: { t.due = $0 ? Calendar.current.startOfDay(for: Date().addingTimeInterval(86400)) : nil; if !$0 { t.timed = false } })).tint(Color.solid)
                if t.due != nil {
                    DatePicker("اليوم", selection: Binding(get: { t.due ?? Date() }, set: { t.due = $0 }), displayedComponents: .date)
                    Toggle("في ساعة محددة", isOn: $t.timed).tint(Color.solid)
                    if t.timed { DatePicker("الساعة", selection: Binding(get: { t.due ?? Date() }, set: { t.due = $0 }), displayedComponents: .hourAndMinute) }
                    else { Text("أنبهك الساعة 9 صباحاً.").font(.footnote).foregroundStyle(Color.soft).frame(maxWidth: .infinity, alignment: .leading) }
                }
            }.panel(14)
            MainButton(title: "احفظ") {
                t.text = t.text.trimmingCharacters(in: .whitespacesAndNewlines); guard !t.text.isEmpty else { return }
                if !t.timed, let d = t.due { t.due = Calendar.current.startOfDay(for: d) }
                if let i = app.mind.todos.firstIndex(where: { $0.id == t.id }) { app.mind.todos[i] = t } else { app.mind.todos.append(t) }
                if t.due != nil { Remind.ask() }; dismiss()
            }
            if old { MainButton(title: "احذف", icon: "trash", quiet: true) { app.mind.todos.removeAll { $0.id == t.id }; dismiss() } }
        }.presentationDetents([.medium, .large])
    }
}
