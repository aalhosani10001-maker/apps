import SwiftUI
import WidgetKit

/// ودجت شاشة القفل
struct LockCircle: View {
    let data: Snapshot, goal: Int
    var body: some View {
        Gauge(value: min(1, Double(data.steps) / Double(max(1, goal)))) {
            Image(systemName: "figure.walk")
        } currentValueLabel: {
            Text(data.steps >= 10_000 ? Fmt.one(Double(data.steps) / 1000) + " ألف" : Fmt.int(data.steps)).minimumScaleFactor(0.5)
        }
        .gaugeStyle(.accessoryCircularCapacity)
    }
}

struct LockWide: View {
    let data: Snapshot, goal: Int
    let weight: Double
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(Fmt.int(data.steps)).font(.system(size: 22, weight: .bold)).widgetAccentable()
                Text("خطوة").font(.system(size: 14))
            }
            Gauge(value: min(1, Double(data.steps) / Double(max(1, goal)))) { EmptyView() }.gaugeStyle(.accessoryLinearCapacity)
            Text("\(Fmt.km(data.meters)) كم، \(data.calories(weight: weight)) سعرة").font(.system(size: 13))
        }
        .lineLimit(1).minimumScaleFactor(0.7).fontDesign(.rounded)
        .frame(maxWidth: .infinity, alignment: .leading)
        .environment(\.layoutDirection, .rightToLeft)
    }
}
