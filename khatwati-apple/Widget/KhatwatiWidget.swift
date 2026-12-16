import SwiftUI
import WidgetKit

struct StepsEntry: TimelineEntry {
    let date: Date
    var data: Snapshot?
    var goal = 10_000
    var weight = 80
    var asOf: Date?
    var code: String?
}

/// ودجت ثابت عمداً: النوع القابل للتعديل يعلق على الشكل المؤقت بعد التوقيع الخارجي
struct StepsProvider: TimelineProvider {
    func placeholder(in context: Context) -> StepsEntry { StepsEntry(date: .now, data: .demo()) }

    func getSnapshot(in context: Context, completion: @escaping (StepsEntry) -> Void) {
        if context.isPreview { completion(placeholder(in: context)); return }
        Task { completion(await entry()) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<StepsEntry>) -> Void) {
        Task {
            let first = await entry()
            var entries = [first]
            // عند منتصف الليل يبدأ اليوم من الصفر حتى لو تأخر تحديث النظام
            let cal = Calendar.current
            let midnight = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: first.date))!
            if let data = first.data {
                entries.append(StepsEntry(date: midnight, data: data.nextDay(midnight), goal: first.goal, weight: first.weight))
            }
            let next = min(first.date.addingTimeInterval(15 * 60), midnight.addingTimeInterval(60))
            completion(Timeline(entries: entries, policy: .after(next)))
        }
    }

    private func entry() async -> StepsEntry {
        let shared = SharedBox.load()
        var e = StepsEntry(date: .now, goal: shared?.goal ?? 10_000, weight: shared?.weight ?? 80)
        do {
            e.data = try await StepsReader.read()
            SharedBox.save(WidgetReport(date: .now, text: "الحساس يعمل"))
        } catch {
            e.code = StepsReader.code(error)
            if let s = shared, let snap = s.snapshot, Calendar.current.isDateInToday(snap.day) {
                e.data = snap
                e.asOf = s.savedAt
            } else if let c = StepsReader.cached() {
                e.data = c
            }
            SharedBox.save(WidgetReport(date: .now, text: "الحساس رمز \(e.code ?? "؟")، من التطبيق: \(shared == nil ? "لا" : "نعم")"))
        }
        return e
    }
}

struct StepsWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: StepsEntry

    var body: some View {
        Group {
            if let data = entry.data {
                StepsView(data: data,
                          size: family == .systemSmall ? .small : family == .systemMedium ? .medium : .large,
                          goal: entry.goal, weight: Double(entry.weight), asOf: entry.asOf)
            } else {
                NeedsAccessView(code: entry.code)
            }
        }
        .containerBackground(Color.card, for: .widget)
    }
}

@main
struct KhatwatiWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "KhatwatiStepsStatic", provider: StepsProvider()) {
            StepsWidgetView(entry: $0)
        }
        .configurationDisplayName("خطواتي")
        .description("الخطوات والدرج والحرق والمسافة")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
