import CoreMotion
import Foundation

struct DayStat: Codable, Identifiable {
    var date: Date
    var steps: Int
    var id: Date { date }
}

/// مجاميع فترة واحدة (يوم أو ساعة)
struct DayRecord: Codable, Equatable {
    var date: Date
    var steps = 0
    var floors = 0
    var meters = 0.0
    /// حرق نشط مقاس من الصحة أو الساعة
    var active: Double?
    /// دقائق التمرين من الصحة
    var minutes: Int?

    /// حرق المشي والصعود التقديري، بلا حرق الجسم وقت الراحة
    func estimate(_ kg: Double) -> Double { kg * (0.55 * meters / 1000 + 0.028 * Double(floors)) }

    /// الدمج بالأكبر: حساس الآيفون والصحة يعدّان نفس الحركة فلا يُجمعان
    mutating func absorb(_ o: DayRecord) {
        steps = max(steps, o.steps)
        floors = max(floors, o.floors)
        meters = max(meters, o.meters)
        if let v = o.active { active = max(active ?? 0, v) }
        if let v = o.minutes { minutes = max(minutes ?? 0, v) }
    }
}

/// ما يعرضه الودجت: اليوم مع آخر سبعة أيام
struct Snapshot: Codable, Equatable {
    var day: Date
    var steps = 0
    var floors = 0
    var meters = 0.0
    var kcal: Double?
    var week: [DayStat] = []

    static func == (a: Snapshot, b: Snapshot) -> Bool {
        a.day == b.day && a.steps == b.steps && a.floors == b.floors && a.meters == b.meters && a.kcal == b.kcal && a.week.map(\.steps) == b.week.map(\.steps)
    }

    init(day: Date, steps: Int = 0, floors: Int = 0, meters: Double = 0, kcal: Double? = nil, week: [DayStat] = []) {
        self.day = day; self.steps = steps; self.floors = floors; self.meters = meters; self.kcal = kcal; self.week = week
    }

    /// الأيام مرتبة من الأقدم، وآخرها اليوم
    init(days: [DayRecord]) {
        let t = days.last ?? DayRecord(date: Calendar.current.startOfDay(for: Date()))
        self.init(day: t.date, steps: t.steps, floors: t.floors, meters: t.meters, kcal: t.active,
                  week: days.map { DayStat(date: $0.date, steps: $0.steps) })
    }

    func calories(weight: Double) -> Int {
        let e = DayRecord(date: day, steps: steps, floors: floors, meters: meters).estimate(weight)
        return Int(max(kcal ?? 0, e).rounded())
    }

    mutating func absorb(_ o: Snapshot) {
        guard Calendar.current.isDate(day, inSameDayAs: o.day) else { return }
        steps = max(steps, o.steps); floors = max(floors, o.floors); meters = max(meters, o.meters)
        if let k = o.kcal { kcal = max(kcal ?? 0, k) }
        if week.count == o.week.count {
            for i in week.indices { week[i].steps = max(week[i].steps, o.week[i].steps) }
        }
    }

    /// صورة بداية اليوم التالي: أصفار مع إزاحة الأسبوع
    func nextDay(_ date: Date) -> Snapshot {
        Snapshot(day: date, week: Array(week.dropFirst()) + [DayStat(date: date, steps: 0)])
    }

    static func demo(steps: Int = 7482, floors: Int = 12, meters: Double = 5430) -> Snapshot {
        let cal = Calendar.current, today = cal.startOfDay(for: Date())
        let past = [6210, 11340, 8120, 4870, 10260, 9050]
        let week = (past + [steps]).enumerated().map { i, n in
            DayStat(date: cal.date(byAdding: .day, value: i - 6, to: today)!, steps: n)
        }
        return Snapshot(day: today, steps: steps, floors: floors, meters: meters, week: week)
    }
}

final class Once: @unchecked Sendable {
    private let lock = NSLock()
    private var used = false
    func first() -> Bool {
        lock.lock(); defer { lock.unlock() }
        if used { return false }
        used = true
        return true
    }
}

/// ينفذ العملية بمهلة: لا شيء في التطبيق أو الودجت ينتظر إلى ما لا نهاية
func limited<T>(_ seconds: Double, _ op: @escaping () async throws -> T) async throws -> T {
    try await withCheckedThrowingContinuation { c in
        let once = Once()
        let task = Task {
            do { let v = try await op(); if once.first() { c.resume(returning: v) } }
            catch { if once.first() { c.resume(throwing: error) } }
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + seconds) {
            if once.first() { task.cancel(); c.resume(throwing: CocoaError(.userCancelled)) }
        }
    }
}

/// حساس الحركة في الآيفون (يحفظ آخر سبعة أيام فقط)
enum StepsReader {
    private static let pedometer = CMPedometer()
    private static let cacheKey = "lastSnapshot2"

    static func record(_ from: Date, _ to: Date, timeout: Double = 4) async throws -> DayRecord {
        let d: CMPedometerData = try await withCheckedThrowingContinuation { c in
            let once = Once()
            pedometer.queryPedometerData(from: from, to: to) { data, error in
                guard once.first() else { return }
                if let data { c.resume(returning: data) }
                else { c.resume(throwing: error ?? CocoaError(.featureUnsupported)) }
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout) {
                if once.first() { c.resume(throwing: CocoaError(.userCancelled)) }
            }
        }
        let n = d.numberOfSteps.intValue
        return DayRecord(date: from, steps: n, floors: d.floorsAscended?.intValue ?? 0,
                         meters: d.distance?.doubleValue ?? Double(n) * 0.72)
    }

    static func today() async throws -> DayRecord {
        let now = Date()
        return try await record(Calendar.current.startOfDay(for: now), now)
    }

    /// آخر سبعة أيام، وآخرها اليوم
    static func days() async throws -> [DayRecord] {
        let cal = Calendar.current, start = cal.startOfDay(for: Date())
        let t = try await today()
        var out: [DayRecord] = []
        for back in stride(from: 6, to: 0, by: -1) {
            let from = cal.date(byAdding: .day, value: -back, to: start)!
            let to = cal.date(byAdding: .day, value: 1 - back, to: start)!
            out.append((try? await record(from, to, timeout: 1)) ?? DayRecord(date: from))
        }
        return out + [t]
    }

    static func read() async throws -> Snapshot {
        let s = Snapshot(days: try await days())
        if let json = try? JSONEncoder().encode(s) { UserDefaults.standard.set(json, forKey: cacheKey) }
        return s
    }

    /// آخر قراءة ناجحة إن كانت لليوم نفسه
    static func cached() -> Snapshot? {
        guard let json = UserDefaults.standard.data(forKey: cacheKey),
              let s = try? JSONDecoder().decode(Snapshot.self, from: json),
              Calendar.current.isDateInToday(s.day) else { return nil }
        return s
    }

    static func code(_ error: Error) -> String {
        let e = error as NSError
        if e.domain == NSCocoaErrorDomain && e.code == CocoaError.userCancelled.rawValue { return "مهلة" }
        return "\(e.code)"
    }

    static var deniedByUser: Bool {
        [.denied, .restricted].contains(CMPedometer.authorizationStatus())
    }
}

enum Fmt {
    private static let grouped: NumberFormatter = {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "en_US")
        f.numberStyle = .decimal
        return f
    }()
    private static let weekday: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ar@numbers=latn")
        f.dateFormat = "EEEE"
        return f
    }()
    private static let clock: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "h:mm"
        return f
    }()
    private static func arabic(_ f: String) -> DateFormatter {
        let d = DateFormatter()
        d.locale = Locale(identifier: "ar@numbers=latn")
        d.dateFormat = f
        return d
    }
    private static let dm = arabic("d MMMM"), my = arabic("MMMM yyyy"), mon = arabic("MMM"), full = arabic("EEEE d MMMM"), yr = arabic("yyyy")
    static func dayMonth(_ d: Date) -> String { dm.string(from: d) }
    static func monthYear(_ d: Date) -> String { my.string(from: d) }
    static func month(_ d: Date) -> String { mon.string(from: d) }
    static func fullDay(_ d: Date) -> String { full.string(from: d) }
    static func year(_ d: Date) -> String { yr.string(from: d) }
    static func one(_ v: Double) -> String { String(format: "%.1f", locale: Locale(identifier: "en_US"), v) }
    static func clock(_ seconds: Double) -> String {
        let s = max(0, Int(seconds)), h = s / 3600
        return h > 0 ? String(format: "%d:%02d:%02d", locale: Locale(identifier: "en_US"), h, s / 60 % 60, s % 60)
                     : String(format: "%02d:%02d", locale: Locale(identifier: "en_US"), s / 60, s % 60)
    }
    static func duration(_ minutes: Int) -> String {
        minutes < 60 ? "\(minutes) د" : minutes % 60 == 0 ? "\(minutes / 60) س" : "\(minutes / 60) س \(minutes % 60) د"
    }
    static func time(_ d: Date) -> String { clock.string(from: d) }
    static func int(_ n: Int) -> String { grouped.string(from: n as NSNumber) ?? "\(n)" }
    static func km(_ m: Double) -> String { String(format: "%.1f", locale: Locale(identifier: "en_US"), m / 1000) }
    static func day(_ d: Date) -> String {
        let s = weekday.string(from: d)
        return s.hasPrefix("ال") ? String(s.dropFirst(2)) : s
    }
    static func floors(_ n: Int) -> String {
        switch n % 100 {
        case 3...10: return "طوابق"
        default: return "طابق"
        }
    }
}
