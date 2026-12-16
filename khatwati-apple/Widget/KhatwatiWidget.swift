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
        var notes: [String] = []
        do {
            e.data = try await StepsReader.read()
            notes.append("الحساس يعمل")
        } catch {
            e.code = StepsReader.code(error)
            notes.append("الحساس رمز \(e.code ?? "؟")")
        }
        // الصحة تضيف ما مشيته بالساعة وحدها
        if shared?.health == true {
            let cal = Calendar.current, start = cal.startOfDay(for: Date())
            if let list = try? await limited(4, { try await HealthSource.records(from: cal.date(byAdding: .day, value: -6, to: start)!, to: Date()) }), !list.isEmpty {
                let days = (0..<7).map { i -> DayRecord in
                    let d = cal.date(byAdding: .day, value: i - 6, to: start)!
                    return list.first { cal.isDate($0.date, inSameDayAs: d) } ?? DayRecord(date: d)
                }
                let h = Snapshot(days: days)
                if e.data == nil { e.data = h } else { e.data!.absorb(h) }
                notes.append("الصحة تعمل")
            } else { notes.append("الصحة لا ترد") }
        }
        if let s = shared, let snap = s.snapshot, Calendar.current.isDateInToday(snap.day) {
            if e.data == nil { e.data = snap; e.asOf = s.savedAt } else { e.data!.absorb(snap) }
        }
        if e.data == nil { e.data = StepsReader.cached() }
        notes.append("من التطبيق: \(shared == nil ? "لا" : "نعم")")
        SharedBox.save(WidgetReport(date: .now, text: notes.joined(separator: "، ")))
        return e
    }
}

struct StepsWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: StepsEntry

    var body: some View {
        Group {
            if let data = entry.data {
                switch family {
                case .accessoryCircular: LockCircle(data: data, goal: entry.goal)
                case .accessoryRectangular: LockWide(data: data, goal: entry.goal, weight: Double(entry.weight))
                case .accessoryInline: Label("\(Fmt.int(data.steps)) خطوة", systemImage: "figure.walk")
                default:
                    StepsView(data: data,
                              size: family == .systemSmall ? .small : family == .systemMedium ? .medium : .large,
                              goal: entry.goal, weight: Double(entry.weight), asOf: entry.asOf)
                }
            } else if [.accessoryCircular, .accessoryInline, .accessoryRectangular].contains(family) {
                Image(systemName: "figure.walk")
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
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}
