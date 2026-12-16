import CoreMotion
import Foundation

struct DayStat: Codable, Identifiable {
    var date: Date
    var steps: Int
    var id: Date { date }
}

/// قراءة يوم واحد مع آخر سبعة أيام
struct Snapshot: Codable {
    var day: Date
    var steps = 0
    var floors = 0
    var meters = 0.0
    var week: [DayStat] = []

    /// حرق الحركة التقديري (مشي صافٍ + صعود)، بلا حرق الجسم وقت الراحة
    func calories(weight: Double) -> Int {
        Int((weight * (0.55 * meters / 1000 + 0.028 * Double(floors))).rounded())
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

enum StepsReader {
    private static let pedometer = CMPedometer()
    private static let cacheKey = "lastSnapshot"

    /// يرجع دائماً: إن لم يرد الحساس خلال المهلة نرمي خطأ بدل أن يعلق الودجت
    private static func query(_ from: Date, _ to: Date, timeout: Double = 4) async throws -> CMPedometerData {
        try await withCheckedThrowingContinuation { c in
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
    }

    private final class Once: @unchecked Sendable {
        private let lock = NSLock()
        private var used = false
        func first() -> Bool {
            lock.lock(); defer { lock.unlock() }
            if used { return false }
            used = true
            return true
        }
    }

    static func code(_ error: Error) -> String {
        let e = error as NSError
        if e.domain == NSCocoaErrorDomain && e.code == CocoaError.userCancelled.rawValue { return "مهلة" }
        return "\(e.code)"
    }

    static func read() async throws -> Snapshot {
        let cal = Calendar.current, now = Date(), today = cal.startOfDay(for: now)
        let data = try await query(today, now)
        var s = Snapshot(day: today)
        s.steps = data.numberOfSteps.intValue
        s.floors = data.floorsAscended?.intValue ?? 0
        s.meters = data.distance?.doubleValue ?? Double(s.steps) * 0.72
        for back in stride(from: 6, to: 0, by: -1) {
            let from = cal.date(byAdding: .day, value: -back, to: today)!
            let to = cal.date(byAdding: .day, value: 1 - back, to: today)!
            let n = (try? await query(from, to, timeout: 1))?.numberOfSteps.intValue ?? 0
            s.week.append(DayStat(date: from, steps: n))
        }
        s.week.append(DayStat(date: today, steps: s.steps))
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
