import SwiftUI

struct WorkoutsView: View {
    @EnvironmentObject private var model: Model
    @State private var ending = false
    @State private var deleting: Workout?

    var body: some View {
        Screen(title: "التمارين") { EmptyView() } content: {
            if let a = model.active { live(a) } else { choices }
            let list = Array(model.workouts.prefix(50))
            if !list.isEmpty {
                Text("تمارينك السابقة").font(.system(size: 20, weight: .semibold)).padding(.top, 8)
                LazyVStack(spacing: 0) { ForEach(list) { row($0) } }
                    .padding(.horizontal, 20).padding(.vertical, 6).background(Color.card, in: .rect(cornerRadius: 28))
            }
        }
        .confirmationDialog("إنهاء التمرين؟", isPresented: $ending, titleVisibility: .visible) {
            Button("إنهاء وحفظ") { Task { await model.finish() } }
            Button("إلغاء بدون حفظ", role: .destructive) { model.active = nil }
            Button("أكمل التمرين", role: .cancel) {}
        }
        .confirmationDialog("حذف هذا التمرين من خطواتي؟", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button("حذف", role: .destructive) { if let d = deleting { model.removeWorkout(d) } }
            Button("إلغاء", role: .cancel) {}
        }
    }

    private var choices: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
            ForEach(WorkoutKind.allCases) { k in
                Button { withAnimation { model.start(k) } } label: {
                    VStack(spacing: 8) {
                        Image(systemName: k.icon).font(.system(size: 26, weight: .medium)).foregroundStyle(Color.move).frame(height: 32)
                        Text(k.title).font(.system(size: 14, weight: .medium)).lineLimit(1).minimumScaleFactor(0.75)
                    }
                    .frame(maxWidth: .infinity, minHeight: 92)
                    .background(Color.card, in: .rect(cornerRadius: 22))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func live(_ a: ActiveWorkout) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { t in
            let secs = a.seconds(at: t.date)
            let e = a.kind.energy(seconds: secs, meters: model.live.meters, floors: model.live.floors, kg: model.weight)
            VStack(spacing: 20) {
                HStack(spacing: 8) {
                    Image(systemName: a.kind.icon).foregroundStyle(Color.move)
                    Text(a.paused ? "\(a.kind.title)، متوقف" : a.kind.title).fontWeight(.semibold)
                }
                .font(.system(size: 18))
                Text(Fmt.clock(secs)).font(.system(size: 64, weight: .bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                HStack(spacing: 16) {
                    Fact(name: "الحرق", value: Fmt.int(Int(e.kcal)), unit: "سعرة")
                    if a.kind.countsSteps { Fact(name: "الخطوات", value: Fmt.int(model.live.steps)) }
                }
                if a.kind.countsSteps {
                    HStack(spacing: 16) {
                        Fact(name: "المسافة", value: String(format: "%.2f", locale: Locale(identifier: "en_US"), model.live.meters / 1000), unit: "كم")
                        if a.kind == .stairs { Fact(name: "الطوابق", value: "\(model.live.floors)") }
                        else { Fact(name: "وقت الكيلو", value: model.live.meters > 100 ? Fmt.clock(secs / (model.live.meters / 1000)) : "—") }
                    }
                }
                HStack(spacing: 12) {
                    Button { model.togglePause() } label: {
                        Text(a.paused ? "أكمل" : "توقف").font(.system(size: 17, weight: .semibold))
                            .frame(maxWidth: .infinity, minHeight: 50).background(Color.ink.opacity(0.08), in: .capsule)
                    }
                    .buttonStyle(.plain)
                    MainButton(title: "إنهاء") { ending = true }
                }
            }
            .card(24)
        }
    }

    private func row(_ w: Workout) -> some View {
        HStack(spacing: 14) {
            Image(systemName: w.kind.icon).font(.system(size: 20, weight: .medium)).foregroundStyle(Color.move).frame(width: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(w.kind.title).font(.system(size: 16, weight: .medium))
                Text([Fmt.dayMonth(w.start), w.source].compactMap { $0 }.joined(separator: "، ")).font(.system(size: 13)).foregroundStyle(Color.soft).lineLimit(1)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(Fmt.duration(max(1, Int(w.seconds / 60)))).font(.system(size: 16, weight: .semibold))
                Text(w.meters > 50 ? "\(Fmt.one(w.meters / 1000)) كم، \(Int(w.kcal)) سعرة" : "\(Int(w.kcal)) سعرة").font(.system(size: 13)).foregroundStyle(Color.soft)
            }
            if w.source == nil {
                Button { deleting = w } label: {
                    Image(systemName: "trash").font(.system(size: 15)).foregroundStyle(Color.soft).frame(width: 32, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel("حذف")
            }
        }
        .frame(minHeight: 62)
    }
}
