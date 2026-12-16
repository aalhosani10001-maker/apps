import SwiftUI

/// أرقام السجل التي تُبنى عليها الأوسمة والتحديات
struct Stats {
    var bestSteps = 0, bestFloors = 0, bestKm = 0.0, totalSteps = 0, totalKm = 0.0, bestStreak = 0, goalDays = 0, workouts = 0, weights = 0
    var weekSteps = 0, weekFloors = 0, weekGoalDays = 0, weekWorkouts = 0

    @MainActor init(_ m: Model) {
        let cal = Calendar.current
        let week = cal.dateInterval(of: .weekOfYear, for: Date())!
        var run = 0, last: Date?
        for r in m.book.days.values.sorted(by: { $0.date < $1.date }) {
            bestSteps = max(bestSteps, r.steps); bestFloors = max(bestFloors, r.floors); bestKm = max(bestKm, r.meters / 1000)
            totalSteps += r.steps; totalKm += r.meters / 1000
            if r.steps >= m.goal {
                goalDays += 1
                let next = last.map { cal.isDate(cal.date(byAdding: .day, value: 1, to: $0)!, inSameDayAs: r.date) } ?? false
                run = next ? run + 1 : 1
                last = r.date
                bestStreak = max(bestStreak, run)
            }
            if week.contains(r.date) {
                weekSteps += r.steps; weekFloors += r.floors
                if r.steps >= m.goal { weekGoalDays += 1 }
            }
        }
        workouts = m.workouts.count
        weekWorkouts = m.workouts.filter { week.contains($0.start) }.count
        weights = m.book.weights.count
    }
}

struct Badge: Identifiable, Equatable {
    let id: String, title: String, detail: String, icon: String, points: Int
    let progress: (Stats) -> Double
    static func == (a: Badge, b: Badge) -> Bool { a.id == b.id }

    static let all: [Badge] = [
        Badge(id: "goal1", title: "أول هدف", detail: "صل هدفك يوماً واحداً", icon: "flag.fill", points: 10) { Double($0.goalDays) },
        Badge(id: "streak3", title: "3 أيام متتالية", detail: "صل هدفك 3 أيام ورا بعض", icon: "bolt.fill", points: 20) { Double($0.bestStreak) / 3 },
        Badge(id: "streak7", title: "أسبوع كامل", detail: "صل هدفك 7 أيام ورا بعض", icon: "calendar", points: 50) { Double($0.bestStreak) / 7 },
        Badge(id: "streak30", title: "شهر كامل", detail: "صل هدفك 30 يوماً ورا بعض", icon: "crown.fill", points: 200) { Double($0.bestStreak) / 30 },
        Badge(id: "day15", title: "يوم 15 ألف", detail: "امشِ 15,000 خطوة في يوم", icon: "figure.walk", points: 30) { Double($0.bestSteps) / 15_000 },
        Badge(id: "day20", title: "يوم 20 ألف", detail: "امشِ 20,000 خطوة في يوم", icon: "figure.run", points: 60) { Double($0.bestSteps) / 20_000 },
        Badge(id: "km10", title: "10 كم في يوم", detail: "اقطع 10 كيلومترات في يوم", icon: "map.fill", points: 40) { $0.bestKm / 10 },
        Badge(id: "floors20", title: "متسلق", detail: "اصعد 20 طابقاً في يوم", icon: "figure.stairs", points: 30) { Double($0.bestFloors) / 20 },
        Badge(id: "floors50", title: "قمة البرج", detail: "اصعد 50 طابقاً في يوم", icon: "building.2.fill", points: 80) { Double($0.bestFloors) / 50 },
        Badge(id: "workout1", title: "أول تمرين", detail: "أكمل تمريناً واحداً", icon: "stopwatch.fill", points: 10) { Double($0.workouts) },
        Badge(id: "workout25", title: "25 تمريناً", detail: "أكمل 25 تمريناً", icon: "dumbbell.fill", points: 80) { Double($0.workouts) / 25 },
        Badge(id: "weight10", title: "متابع وزنه", detail: "سجّل وزنك 10 مرات", icon: "scalemass.fill", points: 30) { Double($0.weights) / 10 },
        Badge(id: "total100k", title: "100 ألف خطوة", detail: "مجموع خطواتك 100,000", icon: "star.fill", points: 30) { Double($0.totalSteps) / 100_000 },
        Badge(id: "total1m", title: "مليون خطوة", detail: "مجموع خطواتك 1,000,000", icon: "medal.fill", points: 150) { Double($0.totalSteps) / 1_000_000 },
        Badge(id: "km160", title: "دبي إلى أبوظبي", detail: "اقطع 140 كم بالمجموع", icon: "road.lanes", points: 60) { $0.totalKm / 140 },
    ]
}

struct ChallengesView: View {
    @EnvironmentObject private var model: Model

    var body: some View {
        let s = Stats(model)
        let points = Badge.all.filter { model.book.badges[$0.id] != nil }.reduce(0) { $0 + $1.points }
        let level = points / 100 + 1
        Screen(title: "التحديات") { EmptyView() } content: {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text("المستوى \(level)").font(.system(size: 34, weight: .bold))
                    Spacer()
                    Text("\(Fmt.int(points)) نقطة").font(.system(size: 16)).foregroundStyle(Color.soft)
                }
                ProgressLine(value: Double(points % 100) / 100, height: 12)
                Text("باقي \(100 - points % 100) نقطة للمستوى \(level + 1)").font(.system(size: 15)).foregroundStyle(Color.soft)
            }
            .card()
            Text("هذا الأسبوع").font(.system(size: 20, weight: .semibold)).padding(.top, 8)
            VStack(spacing: 20) {
                week("امشِ \(Fmt.int(model.goal * 6)) خطوة", s.weekSteps, model.goal * 6)
                week("صل هدفك 5 أيام", s.weekGoalDays, 5)
                week("اصعد 40 طابقاً", s.weekFloors, 40)
                week("أكمل 3 تمارين", s.weekWorkouts, 3)
            }
            .card()
            Text("الأوسمة").font(.system(size: 20, weight: .semibold)).padding(.top, 8)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
                ForEach(Badge.all) { b in BadgeTile(badge: b, earned: model.book.badges[b.id] != nil, progress: b.progress(s)) }
            }
        }
    }

    private func week(_ name: String, _ value: Int, _ target: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(name).font(.system(size: 16, weight: .medium))
                Spacer()
                if value >= target { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.move).accessibilityLabel("مكتمل") }
                else { Text("\(Fmt.int(value)) من \(Fmt.int(target))").font(.system(size: 14)).foregroundStyle(Color.soft) }
            }
            ProgressLine(value: Double(value) / Double(max(1, target)), height: 8)
        }
    }
}

struct BadgeTile: View {
    let badge: Badge, earned: Bool, progress: Double
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: badge.icon).font(.system(size: 24, weight: .semibold))
                .foregroundStyle(earned ? Color.white : Color.soft)
                .frame(width: 56, height: 56)
                .background(earned ? Color.solid : Color.ink.opacity(0.08), in: .circle)
            Text(badge.title).font(.system(size: 14, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
            Text(badge.detail).font(.system(size: 12)).foregroundStyle(Color.soft).multilineTextAlignment(.center).lineLimit(2, reservesSpace: true)
            ProgressLine(value: earned ? 1 : progress, height: 4)
        }
        .padding(12).frame(maxWidth: .infinity)
        .background(Color.card, in: .rect(cornerRadius: 22))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(badge.title)، \(badge.detail)، \(earned ? "حصلت عليه" : "\(Int(min(1, progress) * 100)) بالمئة")")
    }
}

struct NewBadgesView: View {
    let badges: [Badge]
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: badges.count == 1 ? badges[0].icon : "trophy.fill").font(.system(size: 48, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 112, height: 112).background(Color.solid, in: .circle)
                .symbolEffect(.bounce, value: badges.count)
            Text(badges.count == 1 ? "وسام جديد: \(badges[0].title)" : "حصلت على \(badges.count) أوسمة").font(.system(size: 24, weight: .bold)).multilineTextAlignment(.center)
            if badges.count > 1 {
                Text(badges.map(\.title).joined(separator: "، ")).font(.system(size: 16)).foregroundStyle(Color.soft).multilineTextAlignment(.center)
            }
            MainButton(title: "تمام") { dismiss() }
        }
        .padding(28).foregroundStyle(Color.ink)
        .presentationDetents([.medium])
        .presentationBackground(Color.card)
        .sensoryFeedback(.success, trigger: badges.count, condition: { _, _ in true })
    }
}
