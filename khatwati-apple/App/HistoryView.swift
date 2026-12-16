import SwiftUI

enum Period: String, CaseIterable, Identifiable {
    case day = "يوم", week = "أسبوع", month = "شهر", year = "سنة"
    var id: String { rawValue }
    var unit: Calendar.Component { switch self { case .day: .day; case .week: .weekOfYear; case .month: .month; case .year: .year } }
    var previous: String { switch self { case .day: "اليوم السابق"; case .week: "الأسبوع السابق"; case .month: "الشهر السابق"; case .year: "السنة السابقة" } }
}

enum Metric: String, CaseIterable, Identifiable {
    case steps = "الخطوات", distance = "المسافة", energy = "الحرق", floors = "الدرج"
    var id: String { rawValue }
    var icon: String { switch self { case .steps: "figure.walk"; case .distance: "map.fill"; case .energy: "flame.fill"; case .floors: "figure.stairs" } }
    var unit: String { switch self { case .steps: "خطوة"; case .distance: "كم"; case .energy: "سعرة"; case .floors: "طابق" } }
    func text(_ v: Double) -> String { self == .distance ? (v >= 100 ? Fmt.int(Int(v.rounded())) : Fmt.one(v)) : Fmt.int(Int(v.rounded())) }
}

struct Bucket: Identifiable {
    let id: Int
    let label: String, title: String
    let value: Double
    var now = false
}

struct HistoryView: View {
    @EnvironmentObject private var model: Model
    @State private var period: Period = Period.allCases[ProcessInfo.processInfo.arguments.contains("-month") ? 2 : 1]
    @State private var metric: Metric = .steps
    @State private var back = 0
    @State private var hours: [DayRecord] = []
    @State private var picked: Int?
    @State private var share: ShareItem?
    private let cal = Calendar.current

    var body: some View {
        let range = interval(back), list = buckets(range), total = list.reduce(0) { $0 + $1.value }
        Screen(title: "السجل") {
            IconButton(icon: "square.and.arrow.up", label: "مشاركة") { share = image(range, list, total) }
        } content: {
            Picker("الفترة", selection: $period) { ForEach(Period.allCases) { Text($0.rawValue).tag($0) } }
                .pickerStyle(.segmented)
            HStack(spacing: 8) {
                ForEach(Metric.allCases) { m in
                    Button { metric = m; picked = nil } label: {
                        VStack(spacing: 4) {
                            Image(systemName: m.icon).font(.system(size: 17, weight: .semibold))
                            Text(m.rawValue).font(.system(size: 13, weight: .medium))
                        }
                        .foregroundStyle(metric == m ? Color.white : Color.ink)
                        .frame(maxWidth: .infinity, minHeight: 58)
                        .background(metric == m ? Color.solid : Color.card, in: .rect(cornerRadius: 18))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(metric == m ? .isSelected : [])
                }
            }
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    IconButton(icon: "chevron.backward", label: "السابق") { back += 1 }
                    Spacer()
                    Text(title(range)).font(.system(size: 16, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer()
                    IconButton(icon: "chevron.forward", label: "التالي") { back -= 1 }.disabled(back == 0).opacity(back == 0 ? 0.25 : 1)
                }
                let pick = picked.flatMap { i in list.first { $0.id == i } }
                VStack(alignment: .leading, spacing: 0) {
                    Text(pick?.title ?? "المجموع").font(.system(size: 14)).foregroundStyle(Color.soft)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(metric.text(pick?.value ?? total)).font(.system(size: 40, weight: .bold)).contentTransition(.numericText())
                        Text(metric.unit).font(.system(size: 16)).foregroundStyle(Color.soft)
                    }
                }
                BarsChart(list: list, goal: metric == .steps && (period == .week || period == .month) ? Double(model.goal) : nil, picked: $picked)
                    .frame(height: 200)
                if period == .day && hours.isEmpty && total == 0 {
                    Text("تفصيل الساعات متوفر لآخر 7 أيام، أو لكل الأيام بعد ربط الصحة.").font(.system(size: 14)).foregroundStyle(Color.soft)
                }
            }
            .card()
            facts(range, list, total)
            if period == .week || period == .month { days(range) }
        }
        .onChange(of: period) { back = 0; picked = nil }
        .onChange(of: back) { picked = nil }
        .task(id: "\(period.rawValue)\(back)\(model.ready)") {
            hours = []
            if period == .day { hours = await model.hours(of: range.start) }
        }
        .sheet(item: $share) { ShareSheet(item: $0.value) }
    }

    // MARK: الحساب
    private func interval(_ back: Int) -> DateInterval {
        let d = cal.date(byAdding: period.unit, value: -back, to: Date())!
        return cal.dateInterval(of: period.unit, for: d)!
    }

    private func value(_ r: DayRecord, hourly: Bool = false) -> Double {
        switch metric {
        case .steps: Double(r.steps)
        case .distance: r.meters / 1000
        case .energy: hourly ? max(r.active ?? 0, r.estimate(model.weight)) : model.kcal(r)
        case .floors: Double(r.floors)
        }
    }

    private func dates(_ r: DateInterval) -> [Date] {
        var out: [Date] = [], d = r.start
        while d < r.end { out.append(d); d = cal.date(byAdding: .day, value: 1, to: d)! }
        return out
    }

    private func sum(_ r: DateInterval, until limit: Date = .distantFuture) -> Double {
        dates(r).filter { $0 <= limit }.reduce(0) { $0 + value(model.record($1)) }
    }

    private func buckets(_ r: DateInterval) -> [Bucket] {
        switch period {
        case .day:
            return (0..<24).map { h in
                let rec = hours.first { cal.component(.hour, from: $0.date) == h }
                return Bucket(id: h, label: h % 6 == 0 ? "\(h)" : "", title: "الساعة \(h):00", value: rec.map { value($0, hourly: true) } ?? 0,
                              now: back == 0 && h == cal.component(.hour, from: Date()))
            }
        case .week:
            return dates(r).enumerated().map { i, d in
                Bucket(id: i, label: Fmt.day(d), title: Fmt.fullDay(d), value: value(model.record(d)), now: cal.isDateInToday(d))
            }
        case .month:
            return dates(r).enumerated().map { i, d in
                Bucket(id: i, label: i % 5 == 0 ? "\(i + 1)" : "", title: Fmt.fullDay(d), value: value(model.record(d)), now: cal.isDateInToday(d))
            }
        case .year:
            return (0..<12).map { i in
                let m = cal.date(byAdding: .month, value: i, to: r.start)!
                return Bucket(id: i, label: "\(i + 1)", title: Fmt.monthYear(m), value: sum(cal.dateInterval(of: .month, for: m)!), now: cal.isDate(m, equalTo: Date(), toGranularity: .month))
            }
        }
    }

    private func title(_ r: DateInterval) -> String {
        switch period {
        case .day: return back == 0 ? "اليوم" : back == 1 ? "أمس" : Fmt.fullDay(r.start)
        case .week: return back == 0 ? "هذا الأسبوع" : "\(Fmt.dayMonth(r.start)) إلى \(Fmt.dayMonth(r.end.addingTimeInterval(-3600)))"
        case .month: return Fmt.monthYear(r.start)
        case .year: return Fmt.year(r.start)
        }
    }

    private func facts(_ r: DateInterval, _ list: [Bucket], _ total: Double) -> some View {
        let recorded = dates(r).map { model.record($0) }.filter { value($0) > 0 }
        let best = recorded.max { value($0) < value($1) }
        let prev = interval(back + 1)
        // نقارن بنفس الجزء المنقضي من الفترة حتى تكون المقارنة عادلة
        let passed = back == 0 ? cal.date(byAdding: period.unit, value: -1, to: Date())! : .distantFuture
        let before = period == .day ? value(model.record(prev.start)) : sum(prev, until: passed)
        return VStack(spacing: 16) {
            if period != .day {
                HStack(spacing: 16) {
                    Fact(name: "متوسط اليوم", value: recorded.isEmpty ? "—" : metric.text(total / Double(recorded.count)), unit: recorded.isEmpty ? "" : metric.unit)
                    Fact(name: best.map { "أفضل يوم، \(Fmt.dayMonth($0.date))" } ?? "أفضل يوم", value: best.map { metric.text(value($0)) } ?? "—")
                }
            }
            HStack(spacing: 16) {
                if period != .day { Fact(name: "أيام وصلت فيها الهدف", value: "\(recorded.filter { $0.steps >= model.goal }.count)", unit: "من \(recorded.count)") }
                if period == .day && back == 0 {
                    Fact(name: "أمس كامل اليوم", value: before > 0 ? metric.text(before) : "—", unit: before > 0 ? metric.unit : "")
                } else {
                    Fact(name: "عن \(period.previous)", value: change(total, before))
                }
            }
        }
        .card()
    }

    private func change(_ a: Double, _ b: Double) -> String {
        guard b > 0 else { return "—" }
        let p = Int(((a - b) / b * 100).rounded())
        return p == 0 ? "نفسه" : "\(abs(p))% \(p > 0 ? "أعلى" : "أقل")"
    }

    private func days(_ r: DateInterval) -> some View {
        let list = dates(r).filter { $0 <= Date() }.reversed().map { model.record($0) }
        return VStack(spacing: 0) {
            ForEach(Array(list.enumerated()), id: \.offset) { i, d in
                if i > 0 { Divider() }
                HStack {
                    Text(cal.isDateInToday(d.date) ? "اليوم" : Fmt.fullDay(d.date)).font(.system(size: 16))
                    Spacer()
                    if d.steps >= model.goal { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.move).accessibilityLabel("وصلت الهدف") }
                    Text(value(d) > 0 ? metric.text(value(d)) : "—").font(.system(size: 16, weight: .semibold))
                }
                .padding(.vertical, 12)
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 6).background(Color.card, in: .rect(cornerRadius: 28))
    }

    private func image(_ r: DateInterval, _ list: [Bucket], _ total: Double) -> ShareItem? {
        let v = VStack(alignment: .leading, spacing: 18) {
            Text("خطواتي").font(.system(size: 20, weight: .bold)).foregroundStyle(Color.move)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(metric.rawValue)، \(title(r))").font(.system(size: 17)).foregroundStyle(Color.soft)
                Text("\(metric.text(total)) \(metric.unit)").font(.system(size: 44, weight: .bold)).lineLimit(1).minimumScaleFactor(0.6)
            }
            BarsChart(list: list, goal: nil, picked: .constant(nil)).frame(height: 200)
        }
        .foregroundStyle(Color.ink).padding(28).frame(width: 400).background(Color.card).arabicScreen().environment(\.colorScheme, .light)
        let k = ImageRenderer(content: v)
        k.scale = 3
        return k.uiImage.map { ShareItem(value: $0) }
    }
}

extension Model {
    /// تفصيل يوم بالساعات من الصحة، أو من الحساس لآخر سبعة أيام
    func hours(of day: Date) async -> [DayRecord] {
        let cal = Calendar.current, start = cal.startOfDay(for: day), end = min(Date(), cal.date(byAdding: .day, value: 1, to: start)!)
        if demo {
            var sample: [DayRecord] = []
            for h in 6..<19 {
                let steps = 120 + (h * 733) % 1100, meters = Double(90 + (h * 533) % 800)
                sample.append(DayRecord(date: start.addingTimeInterval(Double(h) * 3600), steps: steps, floors: h % 3, meters: meters))
            }
            return sample
        }
        var out: [Int: DayRecord] = [:]
        if healthOn, let h = try? await limited(10, { try await HealthSource.records(from: start, to: end, hourly: true) }) {
            for r in h { out[cal.component(.hour, from: r.date)] = r }
        }
        if start > Date().addingTimeInterval(-7 * 86_400) {
            var t = start
            while t < end {
                let next = min(end, t.addingTimeInterval(3600))
                guard let r = try? await StepsReader.record(t, next, timeout: 1) else { break }
                let h = cal.component(.hour, from: t)
                if out[h] == nil { out[h] = r } else { out[h]!.absorb(r) }
                t = next
            }
        }
        return Array(out.values)
    }
}

/// أعمدة من اليمين لليسار، تُلمس لعرض قيمتها
struct BarsChart: View {
    let list: [Bucket]
    let goal: Double?
    @Binding var picked: Int?

    var body: some View {
        let top = max(goal ?? 0, list.map(\.value).max() ?? 0, 1)
        HStack(alignment: .bottom, spacing: list.count > 12 ? 3 : 8) {
            ForEach(list) { b in
                VStack(spacing: 6) {
                    GeometryReader { g in
                        VStack(spacing: 0) {
                            Spacer(minLength: 0)
                            RoundedRectangle(cornerRadius: list.count > 12 ? 3 : 7)
                                .fill(b.value == 0 ? Color.ink.opacity(0.08) : Color.move.opacity(strong(b) ? 1 : 0.35))
                                .frame(height: max(4, g.size.height * b.value / top))
                        }
                    }
                    Color.clear.frame(height: 16).overlay {
                        Text(b.label).font(.system(size: 12, weight: b.now ? .semibold : .regular))
                            .foregroundStyle(b.now ? Color.ink : Color.soft).fixedSize()
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture { withAnimation(.snappy) { picked = picked == b.id ? nil : b.id } }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(b.title): \(Int(b.value.rounded()))")
            }
        }
        .background(alignment: .top) {
            if let goal {
                GeometryReader { g in
                    let y = (g.size.height - 22) * (1 - goal / top)
                    Path { p in p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: g.size.width, y: y)) }
                        .stroke(Color.soft.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                }
            }
        }
    }

    private func strong(_ b: Bucket) -> Bool { picked == nil ? (b.now || !list.contains { $0.now }) : picked == b.id }
}
