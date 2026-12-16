import SwiftUI

struct WeightView: View {
    @EnvironmentObject private var model: Model
    @State private var adding = false
    @State private var months = 3
    @State private var deleting: WeightEntry?

    var body: some View {
        let all = model.book.weights
        Screen(title: "الوزن") {
            IconButton(icon: "plus", label: "أضف وزناً") { adding = true }
        } content: {
            if let last = all.last {
                current(last, all)
                chart(all)
                history(all)
            } else {
                VStack(spacing: 14) {
                    Image(systemName: "scalemass.fill").font(.system(size: 44)).foregroundStyle(Color.move)
                    Text("سجّل وزنك الأول").font(.system(size: 20, weight: .semibold))
                    Text("نتابع تغيّره ونحسب عليه حرقك.").font(.system(size: 15)).foregroundStyle(Color.soft)
                    MainButton(title: "أضف وزنك", icon: "plus") { adding = true }
                }
                .frame(maxWidth: .infinity).card(24)
            }
        }
        .sheet(isPresented: $adding) { AddWeightView().environmentObject(model).arabicScreen() }
        .confirmationDialog("حذف هذا الوزن؟", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button("حذف", role: .destructive) { if let d = deleting { model.removeWeight(d) } }
            Button("إلغاء", role: .cancel) {}
        }
    }

    private func current(_ last: WeightEntry, _ all: [WeightEntry]) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 0) {
                Text(Calendar.current.isDateInToday(last.date) ? "اليوم" : Fmt.fullDay(last.date)).font(.system(size: 14)).foregroundStyle(Color.soft)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(Fmt.one(last.kg)).font(.system(size: 52, weight: .bold)).contentTransition(.numericText())
                    Text("كيلو").font(.system(size: 18)).foregroundStyle(Color.soft)
                }
            }
            HStack(spacing: 16) {
                Fact(name: "عن آخر قياس", value: all.count > 1 ? delta(last.kg - all[all.count - 2].kg) : "—")
                Fact(name: "من البداية", value: all.count > 1 ? delta(last.kg - all[0].kg) : "—")
            }
            if last.fat != nil || model.height > 0 {
                HStack(spacing: 16) {
                    if let f = last.fat { Fact(name: "نسبة الدهون", value: "\(Fmt.one(f))%") }
                    if model.height > 0 { Fact(name: "مؤشر كتلة الجسم", value: Fmt.one(last.kg / pow(Double(model.height) / 100, 2))) }
                }
            }
            if model.targetWeight > 0 {
                let start = all[0].kg, whole = start - model.targetWeight, left = last.kg - model.targetWeight
                let done = whole == 0 ? 1 : min(1, max(0, (start - last.kg) / whole))
                VStack(alignment: .leading, spacing: 8) {
                    ProgressLine(value: whole > 0 && left <= 0 || whole < 0 && left >= 0 ? 1 : done)
                    Text(whole > 0 && left <= 0 || whole < 0 && left >= 0 ? "وصلت وزنك المستهدف \(Fmt.one(model.targetWeight))" : "باقي \(Fmt.one(abs(left))) كيلو للوصول إلى \(Fmt.one(model.targetWeight))")
                        .font(.system(size: 15)).foregroundStyle(Color.soft)
                }
            }
        }
        .card()
    }

    private func delta(_ d: Double) -> String {
        abs(d) < 0.05 ? "ثابت" : "\(d < 0 ? "نزل" : "زاد") \(Fmt.one(abs(d)))"
    }

    private func chart(_ all: [WeightEntry]) -> some View {
        let from = months == 0 ? Date.distantPast : Calendar.current.date(byAdding: .month, value: -months, to: Date())!
        let list = all.filter { $0.date >= from }
        return VStack(spacing: 16) {
            Picker("المدة", selection: $months) {
                Text("شهر").tag(1); Text("3 أشهر").tag(3); Text("سنة").tag(12); Text("الكل").tag(0)
            }
            .pickerStyle(.segmented)
            if list.count > 1 { WeightLine(list: list).frame(height: 190) }
            else { Text("يظهر الرسم بعد قياسين في هذه المدة.").font(.system(size: 15)).foregroundStyle(Color.soft).frame(height: 80) }
        }
        .card()
    }

    private func history(_ all: [WeightEntry]) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(Array(all.reversed().prefix(60))) { w in
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Fmt.fullDay(w.date)).font(.system(size: 16))
                        if w.fromHealth == true { Text("من الصحة").font(.system(size: 13)).foregroundStyle(Color.soft) }
                    }
                    Spacer()
                    Text("\(Fmt.one(w.kg)) كيلو").font(.system(size: 16, weight: .semibold))
                    Button { deleting = w } label: {
                        Image(systemName: "trash").font(.system(size: 15)).foregroundStyle(Color.soft).frame(width: 36, height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityLabel("حذف")
                }
                .frame(minHeight: 52)
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 6).background(Color.card, in: .rect(cornerRadius: 28))
    }
}

/// خط الوزن: الأقدم يميناً والأحدث يساراً
struct WeightLine: View {
    let list: [WeightEntry]

    var body: some View {
        let kgs = list.map(\.kg), lo = kgs.min()!, hi = kgs.max()!, pad = max(0.5, (hi - lo) * 0.15)
        let t0 = list.first!.date, span = max(1, list.last!.date.timeIntervalSince(t0))
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                GeometryReader { g in
                    let pts = list.map { w in
                        CGPoint(x: 6 + (g.size.width - 12) * (1 - w.date.timeIntervalSince(t0) / span),
                                y: g.size.height * (1 - (w.kg - lo + pad) / (hi - lo + 2 * pad)))
                    }
                    ZStack {
                        Path { p in
                            p.move(to: CGPoint(x: pts[0].x, y: g.size.height))
                            pts.forEach { p.addLine(to: $0) }
                            p.addLine(to: CGPoint(x: pts.last!.x, y: g.size.height))
                        }
                        .fill(LinearGradient(colors: [Color.move.opacity(0.22), Color.move.opacity(0)], startPoint: .top, endPoint: .bottom))
                        Path { p in p.addLines(pts) }.stroke(Color.move, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                        Circle().fill(Color.move).frame(width: 12, height: 12).position(pts.last!)
                    }
                    .environment(\.layoutDirection, .leftToRight)
                }
                VStack { Text(Fmt.one(hi)); Spacer(); Text(Fmt.one(lo)) }
                    .font(.system(size: 13)).foregroundStyle(Color.soft)
            }
            HStack { Text(Fmt.dayMonth(t0)); Spacer(); Text(Fmt.dayMonth(list.last!.date)) }
                .font(.system(size: 13)).foregroundStyle(Color.soft)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("من \(Fmt.one(kgs[0])) إلى \(Fmt.one(kgs.last!)) كيلو")
    }
}

/// يقرأ الرقم سواء كُتب بلوحة عربية أو إنجليزية
func decimal(_ s: String) -> Double? {
    let t = s.trimmingCharacters(in: .whitespaces).applyingTransform(.toLatin, reverse: false) ?? s
    return Double(t.map { c in c.wholeNumberValue.map(String.init) ?? (",٫،".contains(c) ? "." : String(c)) }.joined())
}

struct AddWeightView: View {
    @EnvironmentObject private var model: Model
    @Environment(\.dismiss) private var dismiss
    @State private var kg = ""
    @State private var fat = ""
    @State private var date = Date()
    @FocusState private var focused: Bool

    private var entry: WeightEntry? {
        guard let k = decimal(kg), (20...400).contains(k) else { return nil }
        if fat.isEmpty { return WeightEntry(date: date, kg: k) }
        guard let f = decimal(fat), (2...75).contains(f) else { return nil }
        return WeightEntry(date: date, kg: k, fat: f)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Text("وزن جديد").font(.system(size: 24, weight: .bold))
                    Spacer()
                    IconButton(icon: "xmark", label: "إغلاق") { dismiss() }
                }
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    TextField(model.hasWeight ? Fmt.one(model.weight) : "0.0", text: $kg)
                        .font(.system(size: 52, weight: .bold)).keyboardType(.decimalPad).focused($focused).frame(maxWidth: 190)
                    Text("كيلو").font(.system(size: 18)).foregroundStyle(Color.soft)
                }
                HStack {
                    Text("نسبة الدهون، اختياري").font(.system(size: 16))
                    Spacer()
                    TextField("%", text: $fat).keyboardType(.decimalPad).multilineTextAlignment(.center).font(.system(size: 18, weight: .semibold))
                        .frame(width: 84, height: 44).background(Color.page, in: .rect(cornerRadius: 12))
                }
                DatePicker("التاريخ", selection: $date, in: ...Date()).font(.system(size: 16))
                MainButton(title: "حفظ") { if let e = entry { model.addWeight(e); dismiss() } }
                    .disabled(entry == nil).opacity(entry == nil ? 0.4 : 1)
            }
            .padding(24)
        }
        .foregroundStyle(Color.ink).background(Color.card)
        .onAppear { focused = true }
        .presentationDetents([.medium, .large])
    }
}
