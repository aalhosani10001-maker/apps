import Foundation
import HealthKit

struct Vitals: Equatable {
    var heart: Int?
    var heartAt: Date?
    var resting: Int?
    var sleepMinutes: Int?
    var exercise: Int?
    var oxygen: Int?
    /// اسم الجهاز إن وصلت بيانات من ساعة
    var watch: String?
}

/// القراءة والكتابة في تطبيق الصحة. بيانات ساعة أبل تصل من هنا تلقائياً.
enum HealthSource {
    static let store = HKHealthStore()
    private static let bpm = HKUnit.count().unitDivided(by: .minute())

    private static var readTypes: Set<HKObjectType> {
        [HKQuantityType(.stepCount), HKQuantityType(.distanceWalkingRunning), HKQuantityType(.flightsClimbed),
         HKQuantityType(.activeEnergyBurned), HKQuantityType(.appleExerciseTime), HKQuantityType(.heartRate),
         HKQuantityType(.restingHeartRate), HKQuantityType(.oxygenSaturation), HKQuantityType(.bodyMass),
         HKQuantityType(.bodyFatPercentage), HKQuantityType(.height), HKCategoryType(.sleepAnalysis), HKObjectType.workoutType()]
    }

    private static var writeTypes: Set<HKSampleType> {
        var t: Set<HKSampleType> = [HKQuantityType(.bodyMass), HKQuantityType(.bodyFatPercentage), HKQuantityType(.activeEnergyBurned), HKObjectType.workoutType()]
        #if DEBUG
        t.formUnion([HKQuantityType(.stepCount), HKQuantityType(.distanceWalkingRunning), HKQuantityType(.flightsClimbed), HKQuantityType(.heartRate)])
        #endif
        return t
    }

    /// يعرض نافذة الإذن، ويرمي خطأ إن كان التوقيع لا يسمح بالصحة
    static func connect() async throws {
        guard HKHealthStore.isHealthDataAvailable() else { throw CocoaError(.featureUnsupported) }
        try await store.requestAuthorization(toShare: writeTypes, read: readTypes)
    }

    // MARK: المجاميع
    private static func sums(_ id: HKQuantityTypeIdentifier, _ unit: HKUnit, _ from: Date, _ to: Date, _ every: DateComponents) async throws -> [Date: Double] {
        let range = HKQuery.predicateForSamples(withStart: from, end: to, options: .strictStartDate)
        let q = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(id), predicate: range),
            options: .cumulativeSum, anchorDate: from, intervalComponents: every)
        let result = try await q.result(for: store)
        var out: [Date: Double] = [:]
        result.enumerateStatistics(from: from, to: to) { s, _ in
            if let v = s.sumQuantity()?.doubleValue(for: unit), v > 0 { out[s.startDate] = v }
        }
        return out
    }

    /// مجاميع يومية أو بالساعة، بلا تكرار بين الآيفون والساعة (الصحة تتكفل بذلك)
    static func records(from: Date, to: Date, hourly: Bool = false) async throws -> [DayRecord] {
        let every = hourly ? DateComponents(hour: 1) : DateComponents(day: 1)
        async let steps = sums(.stepCount, .count(), from, to, every)
        async let meters = sums(.distanceWalkingRunning, .meter(), from, to, every)
        async let floors = sums(.flightsClimbed, .count(), from, to, every)
        async let active = sums(.activeEnergyBurned, .kilocalorie(), from, to, every)
        async let minutes = sums(.appleExerciseTime, .minute(), from, to, every)
        let s = try await steps
        let m = (try? await meters) ?? [:], f = (try? await floors) ?? [:], a = (try? await active) ?? [:], x = (try? await minutes) ?? [:]
        let dates = Set(s.keys).union(m.keys).union(f.keys).union(a.keys).union(x.keys)
        return dates.sorted().map { d in
            DayRecord(date: d, steps: Int(s[d] ?? 0), floors: Int(f[d] ?? 0), meters: m[d] ?? 0, active: a[d], minutes: x[d].map { Int($0) })
        }
    }

    // MARK: القراءات المفردة
    private static func samples(_ id: HKQuantityTypeIdentifier, limit: Int) async -> [HKQuantitySample] {
        let q = HKSampleQueryDescriptor(predicates: [.quantitySample(type: HKQuantityType(id))],
                                        sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)], limit: limit)
        return (try? await q.result(for: store)) ?? []
    }

    static func vitals() async -> Vitals {
        var v = Vitals()
        let cal = Calendar.current
        if let h = await samples(.heartRate, limit: 1).first, cal.isDateInToday(h.endDate) {
            v.heart = Int(h.quantity.doubleValue(for: bpm).rounded()); v.heartAt = h.endDate
        }
        let recent = Date().addingTimeInterval(-3 * 86_400)
        if let r = await samples(.restingHeartRate, limit: 1).first, r.endDate > recent { v.resting = Int(r.quantity.doubleValue(for: bpm).rounded()) }
        if let o = await samples(.oxygenSaturation, limit: 1).first, o.endDate > recent { v.oxygen = Int((o.quantity.doubleValue(for: .percent()) * 100).rounded()) }
        v.sleepMinutes = await sleep()
        let latest = await samples(.stepCount, limit: 40) + samples(.heartRate, limit: 5)
        v.watch = latest.first { $0.sourceRevision.productType?.hasPrefix("Watch") == true }?.sourceRevision.source.name
        return v
    }

    /// نوم آخر ليلة: من السادسة مساء أمس، مع دمج الفترات المتداخلة بين المصادر
    private static func sleep() async -> Int? {
        let cal = Calendar.current, today = cal.startOfDay(for: Date())
        let from = today.addingTimeInterval(-6 * 3600)
        let p = HKQuery.predicateForSamples(withStart: from, end: Date())
        let q = HKSampleQueryDescriptor(predicates: [.categorySample(type: HKCategoryType(.sleepAnalysis), predicate: p)],
                                        sortDescriptors: [SortDescriptor(\.startDate)])
        let asleep = Set(HKCategoryValueSleepAnalysis.allAsleepValues.map(\.rawValue))
        let list = ((try? await q.result(for: store)) ?? []).filter { asleep.contains($0.value) }
        var total = 0.0, end = Date.distantPast
        for s in list where s.endDate > end {
            total += s.endDate.timeIntervalSince(max(s.startDate, end))
            end = s.endDate
        }
        return total > 0 ? Int(total / 60) : nil
    }

    static func heightCm() async -> Int? {
        await samples(.height, limit: 1).first.map { Int($0.quantity.doubleValue(for: .meterUnit(with: .centi)).rounded()) }
    }

    static func weights() async -> [WeightEntry] {
        let fat = await samples(.bodyFatPercentage, limit: 1000)
        return await samples(.bodyMass, limit: 1000).map { s in
            let f = fat.first { abs($0.endDate.timeIntervalSince(s.endDate)) < 300 }
            return WeightEntry(id: s.uuid, date: s.endDate, kg: s.quantity.doubleValue(for: .gramUnit(with: .kilo)),
                               fat: f.map { $0.quantity.doubleValue(for: .percent()) * 100 }, fromHealth: true)
        }
    }

    static func save(_ w: WeightEntry) async throws {
        var list = [HKQuantitySample(type: HKQuantityType(.bodyMass), quantity: HKQuantity(unit: .gramUnit(with: .kilo), doubleValue: w.kg), start: w.date, end: w.date)]
        if let f = w.fat { list.append(HKQuantitySample(type: HKQuantityType(.bodyFatPercentage), quantity: HKQuantity(unit: .percent(), doubleValue: f / 100), start: w.date, end: w.date)) }
        try await store.save(list)
    }

    // MARK: التمارين
    static func workouts() async -> [Workout] {
        let q = HKSampleQueryDescriptor(predicates: [.workout()], sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)], limit: 100)
        let list = (try? await q.result(for: store)) ?? []
        return list.filter { $0.sourceRevision.source != HKSource.default() }.map { w in
            let kcal = w.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()?.doubleValue(for: .kilocalorie()) ?? 0
            let m = w.statistics(for: HKQuantityType(.distanceWalkingRunning))?.sumQuantity() ?? w.statistics(for: HKQuantityType(.distanceCycling))?.sumQuantity()
            return Workout(id: w.uuid, kind: WorkoutKind(w.workoutActivityType, indoor: w.metadata?[HKMetadataKeyIndoorWorkout] as? Bool ?? false),
                           start: w.startDate, seconds: w.duration, steps: 0, meters: m?.doubleValue(for: .meter()) ?? 0,
                           kcal: kcal, extra: 0, source: w.sourceRevision.source.name)
        }
    }

    static func save(_ w: Workout, pauses: [Pause], end: Date) async throws {
        let c = HKWorkoutConfiguration()
        c.activityType = w.kind.health
        c.locationType = w.kind.indoor ? .indoor : .outdoor
        let b = HKWorkoutBuilder(healthStore: store, configuration: c, device: .local())
        try await b.beginCollection(at: w.start)
        var events: [HKWorkoutEvent] = []
        for p in pauses {
            events.append(HKWorkoutEvent(type: .pause, dateInterval: DateInterval(start: p.start, duration: 0), metadata: nil))
            events.append(HKWorkoutEvent(type: .resume, dateInterval: DateInterval(start: p.end ?? end, duration: 0), metadata: nil))
        }
        if !events.isEmpty { try await b.addWorkoutEvents(events) }
        if w.kcal >= 1 {
            try await b.addSamples([HKQuantitySample(type: HKQuantityType(.activeEnergyBurned), quantity: HKQuantity(unit: .kilocalorie(), doubleValue: w.kcal), start: w.start, end: end)])
        }
        try await b.endCollection(at: end)
        _ = try await b.finishWorkout()
    }

    #if DEBUG
    /// بيانات تجريبية لاختبار القراءة الحقيقية من الصحة في المحاكي
    static func seed() async throws {
        let cal = Calendar.current, today = cal.startOfDay(for: Date())
        func q(_ id: HKQuantityTypeIdentifier, _ u: HKUnit, _ v: Double, _ a: Date, _ b: Date) -> HKQuantitySample {
            HKQuantitySample(type: HKQuantityType(id), quantity: HKQuantity(unit: u, doubleValue: v), start: a, end: b)
        }
        var list: [HKQuantitySample] = []
        for d in 0..<45 {
            let day = cal.date(byAdding: .day, value: -d, to: today)!
            let a = d == 0 ? today.addingTimeInterval(1) : day.addingTimeInterval(9 * 3600), b = a.addingTimeInterval(d == 0 ? 60 : 3000)
            list += [q(.stepCount, .count(), Double(5000 + d * 100), a, b), q(.distanceWalkingRunning, .meter(), 3600 + Double(d) * 70, a, b),
                     q(.flightsClimbed, .count(), 9, a, b), q(.activeEnergyBurned, .kilocalorie(), 410, a, b)]
        }
        list.append(q(.heartRate, bpm, 72, Date().addingTimeInterval(-60), Date().addingTimeInterval(-60)))
        list.append(q(.bodyMass, .gramUnit(with: .kilo), 82.4, Date().addingTimeInterval(-86_400), Date().addingTimeInterval(-86_400)))
        try await store.save(list)
    }
    #endif
}
