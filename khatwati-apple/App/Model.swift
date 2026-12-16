import SwiftUI
import UserNotifications
import WidgetKit

/// كل ما يُحفظ على الجهاز
struct Book: Codable, Equatable {
    var days: [String: DayRecord] = [:]
    var weights: [WeightEntry] = []
    var workouts: [Workout] = []
    var badges: [String: Date] = [:]
    /// أوقات أوزان حذفها المستخدم فلا تعود من الصحة
    var removed: [Date] = []

    static func key(_ d: Date) -> String {
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }

    mutating func absorb(_ list: [DayRecord]) {
        for r in list where r.steps > 0 || r.meters > 0 || r.floors > 0 || (r.active ?? 0) > 0 {
            let k = Self.key(r.date)
            if days[k] == nil { days[k] = r } else { days[k]!.absorb(r) }
        }
    }

    mutating func absorb(weights list: [WeightEntry]) {
        for w in list {
            let known = weights.contains { $0.id == w.id || (abs($0.date.timeIntervalSince(w.date)) < 60 && abs($0.kg - w.kg) < 0.05) }
            let gone = removed.contains { abs($0.timeIntervalSince(w.date)) < 60 }
            if !known && !gone { weights.append(w) }
        }
        weights.sort { $0.date < $1.date }
    }

    mutating func merge(_ o: Book) {
        absorb(Array(o.days.values))
        absorb(weights: o.weights)
        for w in o.workouts where !workouts.contains(where: { $0.id == w.id }) { workouts.append(w) }
        workouts.sort { $0.start > $1.start }
        badges.merge(o.badges) { min($0, $1) }
    }
}

struct ActiveWorkout: Codable, Equatable {
    var kind: WorkoutKind
    var start = Date()
    var pauses: [Pause] = []
    var paused: Bool { pauses.last.map { $0.end == nil } ?? false }

    func seconds(at now: Date) -> Double {
        let off = pauses.reduce(0) { $0 + ($1.end ?? now).timeIntervalSince($1.start) }
        return max(0, now.timeIntervalSince(start) - off)
    }

    /// الفترات الفعلية بلا التوقفات
    func segments(until now: Date) -> [(Date, Date)] {
        var out: [(Date, Date)] = [], from = start
        for p in pauses {
            if p.start > from { out.append((from, p.start)) }
            guard let e = p.end else { return out }
            from = e
        }
        if now > from { out.append((from, now)) }
        return out
    }
}

@MainActor
final class Model: ObservableObject {
    @Published private(set) var book = Book()
    @Published private(set) var vitals = Vitals()
    @Published private(set) var healthWorkouts: [Workout] = []
    @Published private(set) var versusYesterday: Int?
    @Published private(set) var ready = false
    @Published var problem: String?
    @Published var healthProblem: String?
    @Published var newBadges: [Badge] = []
    @Published var active: ActiveWorkout? { didSet { saveActive() } }
    @Published private(set) var live = DayRecord(date: .now)

    @Published var goal: Int { didSet { UserDefaults.standard.set(goal, forKey: "goal"); share() } }
    @Published var height: Int { didSet { UserDefaults.standard.set(height, forKey: "height") } }
    @Published var targetWeight: Double { didSet { UserDefaults.standard.set(targetWeight, forKey: "targetWeight") } }
    @Published var healthOn: Bool { didSet { UserDefaults.standard.set(healthOn, forKey: "healthOn") } }
    @Published var moveReminder: Bool { didSet { UserDefaults.standard.set(moveReminder, forKey: "moveReminder"); remind() } }
    @Published var moveHour: Int { didSet { UserDefaults.standard.set(moveHour, forKey: "moveHour"); remind() } }
    @Published var weighReminder: Bool { didSet { UserDefaults.standard.set(weighReminder, forKey: "weighReminder"); remind() } }
    /// 1 = الأحد
    @Published var weighDay: Int { didSet { UserDefaults.standard.set(weighDay, forKey: "weighDay"); remind() } }

    let demo: Bool
    private var vitalsAt = Date.distantPast
    private var healthDetail = ""
    private let cal = Calendar.current
    private let file = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("khatwati.json")

    init(demo: Bool) {
        self.demo = demo
        let d = UserDefaults.standard
        goal = d.object(forKey: "goal") as? Int ?? 10_000
        height = d.integer(forKey: "height")
        targetWeight = d.double(forKey: "targetWeight")
        healthOn = d.bool(forKey: "healthOn")
        moveReminder = d.bool(forKey: "moveReminder")
        moveHour = d.object(forKey: "moveHour") as? Int ?? 20
        weighReminder = d.bool(forKey: "weighReminder")
        weighDay = d.object(forKey: "weighDay") as? Int ?? 1
        if demo { loadDemo(); return }
        if let raw = try? Data(contentsOf: file) {
            if let b = try? JSONDecoder().decode(Book.self, from: raw) { book = b }
            else { try? raw.write(to: file.appendingPathExtension("damaged")) }
        }
        if let raw = d.data(forKey: "activeWorkout") { active = try? JSONDecoder().decode(ActiveWorkout.self, from: raw) }
    }

    // MARK: قيم محسوبة
    var weight: Double { book.weights.last?.kg ?? UserDefaults.standard.object(forKey: "weight") as? Double ?? 80 }
    var hasWeight: Bool { !book.weights.isEmpty }
    var today: DayRecord { record(Date()) }
    func record(_ d: Date) -> DayRecord { book.days[Book.key(d)] ?? DayRecord(date: cal.startOfDay(for: d)) }

    func kcal(_ r: DayRecord) -> Double {
        let extra = book.workouts.filter { cal.isDate($0.start, inSameDayAs: r.date) }.reduce(0) { $0 + $1.extra }
        return max(r.active ?? 0, r.estimate(weight) + extra)
    }

    var snapshot: Snapshot {
        let start = cal.startOfDay(for: Date())
        var s = Snapshot(days: (0..<7).map { record(cal.date(byAdding: .day, value: $0 - 6, to: start)!) })
        s.kcal = kcal(today)
        return s
    }

    var streak: Int {
        var n = today.steps >= goal ? 1 : 0, d = cal.startOfDay(for: Date())
        while true {
            d = cal.date(byAdding: .day, value: -1, to: d)!
            guard record(d).steps >= goal else { return n }
            n += 1
        }
    }

    var workouts: [Workout] { (book.workouts + healthWorkouts).sorted { $0.start > $1.start } }

    // MARK: التحديث
    func refreshAll() async {
        if demo { return }
        await readSensor(all: true)
        if healthOn { await readHealth(all: true) }
        await compareYesterday()
        ready = true
        checkBadges()
        share()
        remind()
    }

    func refreshToday() async {
        if demo { return }
        let had = today.steps
        await readSensor(all: false)
        if healthOn { await readHealth(all: false) }
        if active != nil { await readLive() }
        if today.steps >= goal && had < goal { checkBadges(); share(); remind() }
    }

    private func readSensor(all: Bool) async {
        do {
            let list = all ? try await StepsReader.days() : [try await StepsReader.today()]
            update { $0.absorb(list) }
            if problem != nil { problem = nil }
        } catch {
            let p = "\((error as NSError).domain) \((error as NSError).code)"
            if problem != p { problem = p }
        }
    }

    private func readHealth(all: Bool) async {
        let start = cal.startOfDay(for: Date())
        let from = all ? cal.date(byAdding: .year, value: -2, to: start)! : start
        do {
            let list = try await limited(all ? 25 : 6) { try await HealthSource.records(from: from, to: Date()) }
            update { $0.absorb(list) }
            if healthProblem != nil { healthProblem = nil }
        } catch { healthProblem = "\((error as NSError).domain) \((error as NSError).code)"; return }
        guard all || Date().timeIntervalSince(vitalsAt) > 60 else { return }
        vitalsAt = Date()
        if let v = try? await limited(8, { await HealthSource.vitals() }), v != vitals { vitals = v }
        guard all else { return }
        if let w = try? await limited(10, { await HealthSource.weights() }) { update { $0.absorb(weights: w) } }
        if let w = try? await limited(10, { await HealthSource.workouts() }) { healthWorkouts = w }
        if height == 0, let h = try? await limited(5, { await HealthSource.heightCm() }) { height = h }
    }

    private func compareYesterday() async {
        let now = Date(), start = cal.startOfDay(for: now)
        let y0 = cal.date(byAdding: .day, value: -1, to: start)!, y1 = cal.date(byAdding: .day, value: -1, to: now)!
        var y = try? await StepsReader.record(y0, y1)
        if healthOn, let h = try? await limited(6, { try await HealthSource.records(from: y0, to: y1) }).first {
            if y == nil { y = h } else { y!.absorb(h) }
        }
        versusYesterday = y.flatMap { $0.steps > 0 ? today.steps - $0.steps : nil }
    }

    func connectHealth() async {
        do {
            // خدمة الصحة قد لا تكون جاهزة لحظة الطلب: نعيد ما عدا رفض التوقيع
            for attempt in 1... {
                do { try await HealthSource.connect(); break } catch {
                    healthDetail = (error as NSError).localizedDescription
                    if (error as NSError).code == 4 || attempt == 4 { throw error }
                    try await Task.sleep(for: .seconds(2))
                }
            }
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-seedHealth") { try await HealthSource.seed() }
            #endif
            healthOn = true
            healthProblem = nil
            await refreshAll()
        } catch {
            healthOn = false
            healthProblem = "\((error as NSError).domain) \((error as NSError).code)"
        }
    }

    private func update(_ change: (inout Book) -> Void) {
        var b = book
        change(&b)
        guard b != book else { return }
        book = b
        if demo { return }
        let f = file
        Task.detached(priority: .utility) { if let raw = try? JSONEncoder().encode(b) { try? raw.write(to: f, options: .atomic) } }
    }

    // MARK: الوزن
    func addWeight(_ w: WeightEntry) {
        update { $0.weights.append(w); $0.weights.sort { $0.date < $1.date } }
        if healthOn && !demo { Task { do { try await HealthSource.save(w) } catch { healthProblem = "حفظ الوزن \((error as NSError).code)" } } }
        checkBadges(); share(); remind()
    }

    func removeWeight(_ w: WeightEntry) {
        update { $0.weights.removeAll { $0.id == w.id }; $0.removed.append(w.date) }
        share()
    }

    // MARK: التمارين
    func start(_ kind: WorkoutKind) { live = DayRecord(date: .now); active = ActiveWorkout(kind: kind) }

    func togglePause() {
        guard var a = active else { return }
        if a.paused { a.pauses[a.pauses.count - 1].end = Date() } else { a.pauses.append(Pause(start: Date())) }
        active = a
    }

    private func readLive() async {
        guard let a = active, a.kind.countsSteps else { return }
        var sum = DayRecord(date: a.start)
        for (from, to) in a.segments(until: Date()) {
            guard let r = try? await StepsReader.record(from, to, timeout: 2) else { continue }
            sum.steps += r.steps; sum.floors += r.floors; sum.meters += r.meters
        }
        live = sum
    }

    func finish() async {
        await readLive()
        guard let a = active else { return }
        let end = Date(), secs = a.seconds(at: end)
        let e = a.kind.energy(seconds: secs, meters: live.meters, floors: live.floors, kg: weight)
        let w = Workout(kind: a.kind, start: a.start, seconds: secs, steps: live.steps, meters: live.meters, kcal: e.kcal, extra: e.extra)
        active = nil
        update { $0.workouts.insert(w, at: 0) }
        if healthOn && !demo {
            do { try await HealthSource.save(w, pauses: a.pauses, end: end) } catch { healthProblem = "حفظ التمرين \((error as NSError).code)" }
        }
        checkBadges(); share()
    }

    func removeWorkout(_ w: Workout) { update { $0.workouts.removeAll { $0.id == w.id } } }

    private func saveActive() {
        if demo { return }
        UserDefaults.standard.set(active.flatMap { try? JSONEncoder().encode($0) }, forKey: "activeWorkout")
    }

    // MARK: الودجت
    func share() {
        if demo { return }
        let info = SharedInfo(goal: goal, weight: Int(weight.rounded()), snapshot: ready ? snapshot : nil, health: healthOn, savedAt: Date())
        Task.detached(priority: .utility) {
            SharedBox.save(info)
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    // MARK: الأوسمة
    func checkBadges() {
        let stats = Stats(self)
        let fresh = Badge.all.filter { book.badges[$0.id] == nil && $0.progress(stats) >= 1 }
        guard !fresh.isEmpty else { return }
        update { b in for f in fresh { b.badges[f.id] = Date() } }
        newBadges = fresh
    }

    // MARK: التذكيرات
    /// تذكير الحركة يُجدول لأسبوع، ويُلغى تذكير اليوم إذا وصل الهدف
    func remind() {
        if demo { return }
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        guard moveReminder || weighReminder else { return }
        let (move, hour, weigh, day, reached) = (moveReminder, moveHour, weighReminder, weighDay, today.steps >= goal), goal = goal
        Task {
            guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }
            func add(_ id: String, _ title: String, _ body: String, _ c: DateComponents, _ repeats: Bool) {
                let n = UNMutableNotificationContent()
                n.title = title; n.body = body; n.sound = .default
                center.add(UNNotificationRequest(identifier: id, content: n, trigger: UNCalendarNotificationTrigger(dateMatching: c, repeats: repeats)))
            }
            if move {
                for d in (reached ? 1 : 0)..<7 {
                    var c = Calendar.current.dateComponents([.year, .month, .day], from: Calendar.current.date(byAdding: .day, value: d, to: Date())!)
                    c.hour = hour; c.minute = 0
                    add("move\(d)", "كم باقي لهدفك؟", "هدفك اليوم \(Fmt.int(goal)) خطوة. مشية قصيرة الآن تفرق.", c, false)
                }
            }
            if weigh {
                var c = DateComponents()
                c.weekday = day; c.hour = 8; c.minute = 0
                add("weigh", "موعد قياس الوزن", "قِس وزنك وسجّله في خطواتي.", c, true)
            }
        }
    }

    // MARK: النسخ والتصدير
    func backupFile() -> URL? {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("نسخة خطواتي \(Book.key(Date())).json")
        guard let raw = try? JSONEncoder().encode(book), (try? raw.write(to: u, options: .atomic)) != nil else { return nil }
        return u
    }

    func tableFile() -> URL? {
        var rows = ["التاريخ,الخطوات,المسافة كم,الطوابق,الحرق,الوزن"]
        let byDay = Dictionary(book.weights.map { (Book.key($0.date), $0.kg) }) { $1 }
        for k in Set(book.days.keys).union(byDay.keys).sorted() {
            let r = book.days[k]
            rows.append([k, "\(r?.steps ?? 0)", Fmt.one((r?.meters ?? 0) / 1000), "\(r?.floors ?? 0)", "\(Int(r.map { kcal($0) } ?? 0))", byDay[k].map { Fmt.one($0) } ?? ""].joined(separator: ","))
        }
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("سجل خطواتي.csv")
        return (try? ("\u{FEFF}" + rows.joined(separator: "\n")).write(to: u, atomically: true, encoding: .utf8)) == nil ? nil : u
    }

    func restore(_ u: URL) -> Bool {
        let scoped = u.startAccessingSecurityScopedResource()
        defer { if scoped { u.stopAccessingSecurityScopedResource() } }
        guard let raw = try? Data(contentsOf: u), let b = try? JSONDecoder().decode(Book.self, from: raw) else { return false }
        update { $0.merge(b) }
        share()
        return true
    }

    var report: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let w = SharedBox.report().map { "\($0.text) — \(Fmt.time($0.date))" } ?? "لا تقرير"
        return """
        خطواتي \(v)
        النظام: \(UIDevice.current.systemVersion)
        الحساس: \(StepsReader.deniedByUser ? "مرفوض" : "غير مرفوض")، خطأ: \(problem ?? "لا يوجد")
        الصحة: \(healthOn ? "مربوطة" : "غير مربوطة")، التوقيع: \(SharedBox.healthInProfile)، خطأ: \(healthProblem ?? "لا يوجد") \(healthDetail)
        الساعة: \(vitals.watch ?? "لا بيانات")
        الأيام: \(book.days.count)، الأوزان: \(book.weights.count)
        القنوات: \(SharedBox.channels)
        الودجت: \(w)
        آخر عطل: \(UserDefaults.standard.string(forKey: "lastCrash") ?? "لا يوجد")
        """
    }

    // MARK: بيانات العرض للّقطات
    private func loadDemo() {
        let start = cal.startOfDay(for: Date())
        for d in 0..<420 {
            let n = d == 0 ? 7482 : 5200 + (d * 2657) % 7900
            let r = DayRecord(date: cal.date(byAdding: .day, value: -d, to: start)!, steps: n, floors: 4 + (d * 7) % 17, meters: Double(n) * 0.726, active: Double(n) * 0.052, minutes: n / 260)
            book.days[Book.key(r.date)] = r
        }
        for (i, d) in stride(from: 120, through: 0, by: -8).enumerated() {
            let wobble = [0, 0.5, -0.3, 0.2][i % 4]
            book.weights.append(WeightEntry(date: cal.date(byAdding: .day, value: -d, to: Date())!, kg: 90 - Double(i) * 0.45 + wobble, fat: 28 - Double(i) * 0.2))
        }
        for (i, k) in [WorkoutKind.walkOut, .strength, .bikeIn, .runIn, .football].enumerated() {
            book.workouts.append(Workout(kind: k, start: Date().addingTimeInterval(-Double(i) * 130_000 - 9000), seconds: 1800 + Double(i) * 420, steps: k.countsSteps ? 3900 : 0, meters: k.countsSteps ? 2900 : 0, kcal: 160 + Double(i) * 35, extra: 0))
        }
        vitals = Vitals(heart: 76, heartAt: Date(), resting: 61, sleepMinutes: 432, oxygen: 98, watch: "ساعة أبل")
        goal = 10_000; height = 175; targetWeight = 78; healthOn = true; versusYesterday = 1240; ready = true
        let s = Stats(self)
        for b in Badge.all where b.progress(s) >= 1 { book.badges[b.id] = Date() }
        if ProcessInfo.processInfo.arguments.contains("-live") {
            active = ActiveWorkout(kind: .walkOut, start: Date().addingTimeInterval(-1284))
            live = DayRecord(date: .now, steps: 2310, floors: 2, meters: 1680)
        }
    }
}
