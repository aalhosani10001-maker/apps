import AppIntents
import SwiftUI
import WidgetKit

struct StepsConfig: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "خطواتي"
    static var description = IntentDescription("الهدف والوزن المستخدم لحساب الحرق")

    @Parameter(title: "هدف الخطوات", default: 10000, inclusiveRange: (1000, 60000))
    var goal: Int

    @Parameter(title: "الوزن بالكيلو", default: 105, inclusiveRange: (30, 250))
    var weight: Int
}

struct StepsEntry: TimelineEntry {
    let date: Date
    let data: Snapshot?
    let goal: Int
    let weight: Int
}

struct StepsProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> StepsEntry {
        StepsEntry(date: .now, data: .demo(), goal: 10_000, weight: 105)
    }

    func snapshot(for c: StepsConfig, in context: Context) async -> StepsEntry {
        let data = context.isPreview ? Snapshot.demo() : await load()
        return StepsEntry(date: .now, data: data, goal: c.goal, weight: c.weight)
    }

    func timeline(for c: StepsConfig, in context: Context) async -> Timeline<StepsEntry> {
        let now = Date(), data = await load()
        var entries = [StepsEntry(date: now, data: data, goal: c.goal, weight: c.weight)]
        // عند منتصف الليل يبدأ اليوم من الصفر حتى لو تأخر تحديث النظام
        let midnight = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now))!
        if let data {
            entries.append(StepsEntry(date: midnight, data: data.nextDay(midnight), goal: c.goal, weight: c.weight))
        }
        let next = min(now.addingTimeInterval(15 * 60), midnight.addingTimeInterval(60))
        return Timeline(entries: entries, policy: .after(next))
    }

    private func load() async -> Snapshot? {
        if let s = try? await StepsReader.read() { return s }
        return StepsReader.cached()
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
                          goal: entry.goal, weight: Double(entry.weight))
            } else {
                NeedsAccessView()
            }
        }
        .containerBackground(Color.card, for: .widget)
    }
}

@main
struct KhatwatiWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "KhatwatiSteps", intent: StepsConfig.self, provider: StepsProvider()) {
            StepsWidgetView(entry: $0)
        }
        .configurationDisplayName("خطواتي")
        .description("الخطوات والدرج والحرق والمسافة")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
