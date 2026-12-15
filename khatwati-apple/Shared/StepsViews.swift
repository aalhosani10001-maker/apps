import AppIntents
import SwiftUI
import WidgetKit

struct RefreshIntent: AppIntent {
    static var title: LocalizedStringResource = "تحديث الخطوات"
    static var isDiscoverable: Bool = false
    func perform() async throws -> some IntentResult { .result() }
}

extension Color {
    private static func pair(_ light: UInt32, _ dark: UInt32) -> Color {
        func ui(_ h: UInt32) -> UIColor {
            UIColor(red: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: 1)
        }
        return Color(UIColor { $0.userInterfaceStyle == .dark ? ui(dark) : ui(light) })
    }
    static let card = pair(0xFFFFFF, 0x16181D)
    static let page = pair(0xF1F3F6, 0x0B0C0F)
    static let ink = pair(0x14171D, 0xF2F4F8)
    static let soft = pair(0x636B7A, 0x9BA3B3)
    static let move = pair(0x2563EB, 0x6C9DFF)
}

enum StepsSize { case small, medium, large }

struct StepsView: View {
    let data: Snapshot
    let size: StepsSize
    var goal = 10_000
    var weight = 105.0
    var refresh = true

    private var share: Double { min(1, Double(data.steps) / Double(max(goal, 1))) }

    var body: some View {
        Group {
            switch size {
            case .small: small
            case .medium: medium
            case .large: large
            }
        }
        .fontDesign(.rounded)
        .foregroundStyle(Color.ink)
        .environment(\.layoutDirection, .rightToLeft)
        .environment(\.locale, Locale(identifier: "ar@numbers=latn"))
    }

    // المربع
    private var small: some View {
        VStack(alignment: .leading, spacing: 0) {
            title
            number(34)
            Spacer(minLength: 4)
            bar(8)
            Spacer(minLength: 8)
            HStack(alignment: .top, spacing: 0) {
                ForEach(Array(metrics.enumerated()), id: \.element.id) { i, m in
                    if i > 0 { Spacer(minLength: 6) }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(m.value).font(.system(size: 16, weight: .semibold))
                        Text(m.unit).font(.system(size: 12)).foregroundStyle(Color.soft)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                }
            }
        }
    }

    // المستطيل العريض
    private var medium: some View {
        HStack(spacing: 24) {
            VStack(alignment: .leading, spacing: 0) {
                title
                number(42)
                Spacer(minLength: 4)
                status
                bar(10).padding(.top, 8)
            }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(metrics.enumerated()), id: \.element.id) { i, m in
                    if i > 0 { Spacer(minLength: 4) }
                    HStack(spacing: 10) {
                        icon(m.icon)
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(m.value).font(.system(size: 18, weight: .semibold))
                            Text(m.unit).font(.system(size: 13)).foregroundStyle(Color.soft)
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    }
                }
            }
            .frame(width: 112, alignment: .leading)
        }
    }

    // الكبير
    private var large: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                title
                Spacer()
                if refresh {
                    Button(intent: RefreshIntent()) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Color.soft)
                            .frame(width: 36, height: 36, alignment: .topTrailing)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("تحديث")
                    .frame(height: 18, alignment: .top)
                }
            }
            number(52)
            status
            bar(12).padding(.top, 10)
            HStack(spacing: 8) {
                ForEach(metrics) { m in
                    HStack(spacing: 8) {
                        icon(m.icon)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(m.value).font(.system(size: 18, weight: .semibold)).minimumScaleFactor(0.7)
                            Text(m.unit).font(.system(size: 13)).foregroundStyle(Color.soft)
                        }
                        .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.vertical, 18)
            WeekBars(week: data.week, goal: goal)
        }
    }

    private var title: some View {
        Text("خطوات اليوم").font(.system(size: 14, weight: .medium)).foregroundStyle(Color.soft).lineLimit(1)
    }

    private func number(_ size: CGFloat) -> some View {
        Text(Fmt.int(data.steps))
            .font(.system(size: size, weight: .bold))
            .contentTransition(.numericText())
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }

    private var status: some View {
        HStack(spacing: 5) {
            if data.steps >= goal {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.move)
                Text("وصلت هدفك")
            } else if data.steps == 0 {
                Text("هدفك \(Fmt.int(goal))")
            } else {
                Text("باقي \(Fmt.int(goal - data.steps))")
            }
        }
        .font(.system(size: 14))
        .foregroundStyle(Color.soft)
        .lineLimit(1)
    }

    private func bar(_ height: CGFloat) -> some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.ink.opacity(0.1))
                if data.steps > 0 {
                    Capsule().fill(Color.move).frame(width: max(height, g.size.width * share)).widgetAccent()
                }
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }

    private func icon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(Color.move)
            .frame(width: 22)
            .accessibilityHidden(true)
    }

    private struct Metric: Identifiable {
        let icon: String, value: String, unit: String
        var id: String { icon }
    }

    private var metrics: [Metric] {
        [Metric(icon: "figure.stairs", value: Fmt.int(data.floors), unit: Fmt.floors(data.floors)),
         Metric(icon: "flame.fill", value: Fmt.int(data.calories(weight: weight)), unit: "سعرة"),
         Metric(icon: "map.fill", value: Fmt.km(data.meters), unit: "كم")]
    }
}

struct WeekBars: View {
    let week: [DayStat]
    let goal: Int

    var body: some View {
        let top = Double(max(goal, week.map(\.steps).max() ?? 0, 1))
        HStack(spacing: 6) {
            ForEach(Array(week.enumerated()), id: \.offset) { i, d in
                let today = i == week.count - 1
                VStack(spacing: 6) {
                    GeometryReader { g in
                        VStack(spacing: 0) {
                            Spacer(minLength: 0)
                            RoundedRectangle(cornerRadius: 6)
                                .fill(d.steps == 0 ? Color.ink.opacity(0.1) : Color.move.opacity(today ? 1 : 0.3))
                                .frame(height: max(6, g.size.height * Double(d.steps) / top))
                        }
                    }
                    Text(today ? "اليوم" : Fmt.day(d.date))
                        .font(.system(size: 12, weight: today ? .semibold : .regular))
                        .foregroundStyle(today ? Color.ink : Color.soft)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(Fmt.day(d.date)): \(Fmt.int(d.steps)) خطوة")
            }
        }
    }
}

struct NeedsAccessView: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "figure.walk").font(.system(size: 30, weight: .semibold)).foregroundStyle(Color.move)
            Text("افتح خطواتي مرة واحدة واسمح بقراءة الحركة")
                .font(.system(size: 14, weight: .medium))
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.8)
        }
        .fontDesign(.rounded)
        .foregroundStyle(Color.ink)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .environment(\.layoutDirection, .rightToLeft)
    }
}

private extension View {
    func widgetAccent() -> some View { widgetAccentable() }
}
