import SwiftUI

struct Txn: Codable, Identifiable, Equatable {
    var id = UUID()
    var at = Date()
    var fils: Int               // بالدرهم × 100
    var merchant: String
    var card: UUID
    var cat: UUID?
    var note = ""
    var source = "pay"          // pay | sms | manual
    var cur: String?            // العملة الأصلية إن لم تكن الدرهم
    var orig: Int?
}

struct Card: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var purpose = ""
    var color = 0
    var limit = 0               // حد شهري، 0 = بلا حد
    var aliases: [String] = []  // اسمها في المحفظة وآخر 4 أرقام من رسائل البنك
}

struct Cat: Codable, Identifiable, Equatable, Hashable {
    var id = UUID()
    var name: String
    var icon: String
    var color: Int
}

struct Prefs: Codable, Equatable {
    var auto = true, startDay = 1, nightly = true, lock = false, welcomed = false
    var lastPay: Date?, lastSms: Date?
    var fixedCardAmounts: Bool?   // إصلاح 1.0.1 نُفّذ
}

struct Book: Codable { var txns: [Txn] = [], cards: [Card] = [], cats: [Cat] = [], prefs = Prefs() }

struct Period: Equatable { let start: Date, end: Date, title: String }
struct Share: Identifiable { let id: UUID?; let cat: Cat?; let fils: Int; let count: Int; let part: Double }

enum Fmt {
    static let ar = Locale(identifier: "ar@numbers=latn")
    static var cal: Calendar = { var c = Calendar(identifier: .gregorian); c.locale = ar; return c }()
    private static let num: NumberFormatter = { let f = NumberFormatter(); f.locale = Locale(identifier: "en_US"); f.numberStyle = .decimal; return f }()
    static func money(_ fils: Int) -> String {
        num.minimumFractionDigits = fils % 100 == 0 ? 0 : 2; num.maximumFractionDigits = 2
        return num.string(from: NSNumber(value: Double(fils) / 100)) ?? "0"
    }
    static func date(_ d: Date, _ f: String) -> String {
        let x = DateFormatter(); x.locale = ar; x.calendar = cal; x.dateFormat = f; return x.string(from: d)
    }
    /// يعزل اسماً أجنبياً حتى لا يقلب ترتيب السطر العربي
    static func iso(_ s: String) -> String { "\u{2068}\(s)\u{2069}" }
    static func line(_ p: [String?]) -> String { "\u{200F}" + p.compactMap { $0 }.map(iso).joined(separator: "، ") }
    static func day(_ d: Date) -> String {
        cal.isDateInToday(d) ? "اليوم" : cal.isDateInYesterday(d) ? "أمس" : date(d, "EEEE d MMMM")
    }
    static func ops(_ n: Int) -> String {
        n == 1 ? "عملية واحدة" : n == 2 ? "عمليتان" : (3...10).contains(n % 100) ? "\(n) عمليات" : "\(n) عملية"
    }
}

@MainActor
final class Store: ObservableObject {
    static let shared = Store()
    @Published private(set) var book = Book()
    @Published var picking: UUID?          // العملية المطلوب تصنيفها الآن
    @Published var testDone: String?       // التصنيف الذي اختاره في التجربة
    @Published var vaultNote = ""
    let demo = ProcessInfo.processInfo.arguments.contains("-demo")
    private let file = URL.documentsDirectory.appending(path: "bitaqati.json")

    var txns: [Txn] { book.txns }
    var cards: [Card] { book.cards }
    var cats: [Cat] { book.cats }
    var prefs: Prefs { get { book.prefs } set { book.prefs = newValue; save() } }
    var pending: [Txn] { txns.filter { ($0.cat == nil || $0.fils == 0) && $0.source != "test" }.sorted { $0.at > $1.at } }

    private init() {
        Vault.shared.onState = { [weak self] s in
            let e = s["error"] as? String
            Task { @MainActor in self?.vaultNote = e.map { "تعذّر الحفظ التلقائي (\($0))" } ?? "" }
        }
        if demo { book = Demo.book(); return }
        if let d = try? Data(contentsOf: file) {
            if let b = try? Self.decoder.decode(Book.self, from: d) { book = b; book.txns.removeAll { $0.source == "test" && $0.at < Date().addingTimeInterval(-3600) }; fixCardAmounts(); return }
            try? FileManager.default.moveItem(at: file, to: file.appendingPathExtension("bad-\(Int(Date().timeIntervalSince1970))"))
            Log.add("ملف البيانات تالف، حُفظ جانباً")
        }
        // تثبيت جديد: ترجع البيانات من خزنة الآيفون إن وُجدت
        if let c = Vault.shared.load(), let b = try? Self.decoder.decode(Book.self, from: Data(c.json.utf8)) {
            book = b; Log.add("رجعت البيانات من الخزنة"); save()
        } else { book.cats = Defaults.cats }
    }

    /// نسخة 1.0.0 كانت تحسب آخر 4 أرقام من البطاقة مبلغاً: تُصفّر هذه العمليات ليُطلب مبلغها الصحيح
    private func fixCardAmounts() {
        guard book.prefs.fixedCardAmounts != true else { return }
        for i in book.txns.indices where book.txns[i].source == "sms" {
            let t = book.txns[i], names = card(t.card)?.aliases ?? []
            if names.contains(where: { $0.count == 4 && Int($0).map { $0 * 100 } == (t.orig ?? t.fils) }) { book.txns[i].fils = 0; Log.add("صُحّح مبلغ أُخذ من رقم البطاقة") }
        }
        book.prefs.fixedCardAmounts = true; save()
    }

    static let encoder: JSONEncoder = { let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; return e }()
    static let decoder: JSONDecoder = { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }()

    func save() {
        guard !demo, let d = try? Self.encoder.encode(book) else { return }
        do { try d.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) }
        catch { Log.add("فشل الحفظ: \(error.localizedDescription)") }
        Vault.shared.save(String(decoding: d, as: UTF8.self))
        Notifier.nightly(pending: pending.count, on: prefs.nightly)
    }

    // MARK: وصول عملية

    /// يسجل العملية ويرجعها، أو يرجع فارغاً إن كانت مكررة دُمجت مع سابقتها
    func receive(money: Parse.Money?, merchant: String, card alias: String, source: String, at: Date = Date()) -> Txn? {
        let fils = money.map { Int((Double($0.fils) * (Parse.pegged[$0.cur] ?? 0)).rounded()) } ?? 0
        if source == "pay" { book.prefs.lastPay = at } else { book.prefs.lastSms = at }
        let shop = merchant.trimmingCharacters(in: .whitespacesAndNewlines)

        if let i = twin(fils: fils, orig: money, merchant: shop, alias: alias, source: source, at: at) {
            if book.txns[i].fils == 0 { book.txns[i].fils = fils }
            if book.txns[i].merchant.isEmpty { book.txns[i].merchant = shop }
            learn(alias, card: book.txns[i].card, keepName: source == "sms")
            save(); return nil
        }
        var t = Txn(at: at, fils: fils, merchant: shop, card: cardID(alias, source: source), source: source)
        if let m = money, m.cur != "AED" { t.cur = m.cur; t.orig = m.fils }
        if prefs.auto { t.cat = sure(shop) }
        book.txns.append(t); save()
        return t
    }

    /// نفس العملية وصلت من الدفع ومن رسالة البنك، أو تكرر التشغيل
    private func twin(fils: Int, orig: Parse.Money?, merchant: String, alias: String, source: String, at: Date) -> Int? {
        book.txns.indices.reversed().first { i in
            let o = book.txns[i], gap = abs(o.at.timeIntervalSince(at))
            if o.source == source {
                return gap < 15 && o.fils == fils && Parse.key(o.merchant) == Parse.key(merchant) && fils > 0
            }
            guard o.source != "manual", gap < 600 else { return false }
            // بطاقة معروفة مختلفة = عملية أخرى
            if let known = known(alias), known != o.card { return false }
            // تشغيل فارغ تماماً من المحفظة: ينتظر رسالة البنك مدة أطول
            let blank = (o.fils == 0 && o.merchant.isEmpty) || (fils == 0 && merchant.isEmpty)
            if o.fils == 0 || fils == 0 { return gap < (blank ? 600 : 180) }
            return o.fils == fils
        }
    }

    private func known(_ alias: String) -> UUID? {
        let a = alias.trimmingCharacters(in: .whitespaces)
        return a.isEmpty ? nil : cards.first { $0.aliases.contains(a) }?.id
    }

    private func learn(_ alias: String, card: UUID, keepName: Bool) {
        let a = alias.trimmingCharacters(in: .whitespaces)
        guard !a.isEmpty, known(a) == nil, let i = book.cards.firstIndex(where: { $0.id == card }) else { return }
        if !keepName, book.cards[i].name.hasPrefix("بطاقة ") { book.cards[i].name = a }
        book.cards[i].aliases.append(a)
    }

    private func cardID(_ alias: String, source: String) -> UUID {
        if let k = known(alias) { return k }
        let a = alias.trimmingCharacters(in: .whitespaces)
        if a.isEmpty, let c = cards.first(where: { $0.name == "بطاقة غير معروفة" }) { return c.id }
        let name = a.isEmpty ? "بطاقة غير معروفة" : source == "sms" ? "بطاقة تنتهي \(a)" : a
        let c = Card(name: name, color: book.cards.count % Palette.cards.count, aliases: a.isEmpty ? [] : [a])
        book.cards.append(c); return c.id
    }

    // MARK: الاقتراح والتعلّم

    private func past(_ merchant: String) -> [UUID] {
        let k = Parse.key(merchant)
        guard !k.isEmpty else { return [] }
        return txns.filter { $0.cat != nil && Parse.key($0.merchant) == k }.sorted { $0.at > $1.at }.compactMap(\.cat)
    }
    /// متجر صُنّف مرتين متتاليتين بنفس التصنيف: يُصنّف وحده
    private func sure(_ merchant: String) -> UUID? {
        let p = past(merchant).prefix(2)
        guard p.count == 2, p.first == p.last, cat(p.first) != nil else { return nil }
        return p.first
    }
    func knows(_ t: Txn) -> Bool { txns.contains { $0.id != t.id && $0.cat != nil && !t.merchant.isEmpty && Parse.key($0.merchant) == Parse.key(t.merchant) } }
    func suggest(_ t: Txn) -> [Cat] {
        var score: [UUID: Double] = [:]
        for (i, c) in past(t.merchant).prefix(10).enumerated() { score[c, default: 0] += 1000 / Double(i + 1) }
        for x in txns.suffix(300) where x.card == t.card { if let c = x.cat { score[c, default: 0] += 1 } }
        return cats.enumerated().sorted {
            let a = score[$0.element.id] ?? 0, b = score[$1.element.id] ?? 0
            return a == b ? $0.offset < $1.offset : a > b
        }.map(\.element)
    }

    // MARK: تعديل

    func card(_ id: UUID?) -> Card? { cards.first { $0.id == id } }
    func cat(_ id: UUID?) -> Cat? { cats.first { $0.id == id } }
    func txn(_ id: UUID?) -> Txn? { txns.first { $0.id == id } }

    func put(_ t: Txn) {
        if let i = book.txns.firstIndex(where: { $0.id == t.id }) { book.txns[i] = t } else { book.txns.append(t) }
        save()
    }
    func classify(_ id: UUID, _ c: UUID) {
        guard var t = txn(id) else { return }
        if t.source == "test" { delete(t); testDone = cat(c)?.name; Log.add("نجحت تجربة التنبيه"); return }
        t.cat = c; put(t)
    }
    func sendTest() async {
        book.txns.removeAll { $0.source == "test" }
        let t = Txn(fils: 2550, merchant: "متجر التجربة", card: UUID(), source: "test")
        book.txns.append(t)
        await Notifier.ask(t, delay: 4)
    }
    func delete(_ t: Txn) { book.txns.removeAll { $0.id == t.id }; save() }
    func put(_ c: Card) {
        if let i = book.cards.firstIndex(where: { $0.id == c.id }) { book.cards[i] = c } else { book.cards.append(c) }
        save()
    }
    func deleteCard(_ c: Card) { book.txns.removeAll { $0.card == c.id }; book.cards.removeAll { $0.id == c.id }; save() }
    /// تنقل كل العمليات والأسماء إلى البطاقة الأخرى
    func merge(_ from: Card, into to: UUID) {
        guard let i = book.cards.firstIndex(where: { $0.id == to }), from.id != to else { return }
        for j in book.txns.indices where book.txns[j].card == from.id { book.txns[j].card = to }
        for a in from.aliases where !book.cards[i].aliases.contains(a) { book.cards[i].aliases.append(a) }
        book.cards.removeAll { $0.id == from.id }; save()
    }
    func put(_ c: Cat) {
        if let i = book.cats.firstIndex(where: { $0.id == c.id }) { book.cats[i] = c } else { book.cats.append(c) }
        save()
    }
    func deleteCat(_ c: Cat) {
        for j in book.txns.indices where book.txns[j].cat == c.id { book.txns[j].cat = nil }
        book.cats.removeAll { $0.id == c.id }; save()
    }
    func moveCats(_ s: IndexSet, _ d: Int) { book.cats.move(fromOffsets: s, toOffset: d); save() }
    func moveCards(_ s: IndexSet, _ d: Int) { book.cards.move(fromOffsets: s, toOffset: d); save() }

    // MARK: الفترات والمجاميع

    func period(_ offset: Int) -> Period {
        let c = Fmt.cal, now = Date(), day = min(max(prefs.startDay, 1), 28)
        var m = c.date(from: c.dateComponents([.year, .month], from: now))!
        if c.component(.day, from: now) < day { m = c.date(byAdding: .month, value: -1, to: m)! }
        m = c.date(byAdding: .month, value: offset, to: m)!
        let s = c.date(byAdding: .day, value: day - 1, to: m)!, e = c.date(byAdding: .month, value: 1, to: s)!
        let last = c.date(byAdding: .day, value: -1, to: e)!
        return Period(start: s, end: e, title: day == 1 ? Fmt.date(s, "MMMM yyyy") : "\(Fmt.date(s, "d MMMM")) إلى \(Fmt.date(last, "d MMMM"))")
    }
    func list(_ p: Period, card: UUID? = nil) -> [Txn] {
        txns.filter { $0.source != "test" && $0.at >= p.start && $0.at < p.end && (card == nil || $0.card == card) }.sorted { $0.at > $1.at }
    }
    static func sum(_ t: [Txn]) -> Int { t.reduce(0) { $0 + $1.fils } }
    func shares(_ t: [Txn]) -> [Share] {
        let total = max(1, Self.sum(t))
        return Dictionary(grouping: t, by: \.cat).map { k, v in
            Share(id: k, cat: cat(k), fils: Self.sum(v), count: v.count, part: Double(Self.sum(v)) / Double(total))
        }.sorted { $0.fils > $1.fils }
    }

    // MARK: نسخة وتصدير

    private func temp(_ name: String, _ d: Data) -> URL? {
        let u = URL.temporaryDirectory.appending(path: name)
        return (try? d.write(to: u)) == nil ? nil : u
    }
    func backup() -> URL? { (try? Self.encoder.encode(book)).flatMap { temp("نسخة بطاقاتي \(stamp).json", $0) } }
    func restore(_ u: URL) -> Bool {
        guard let d = try? Data(contentsOf: u), let b = try? Self.decoder.decode(Book.self, from: d) else { return false }
        book = b; save(); return true
    }
    func table(_ p: Period) -> URL? {
        let q = { (s: String) in "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        var s = "\u{FEFF}التاريخ,الوقت,المبلغ بالدرهم,المتجر,البطاقة,التصنيف,ملاحظة\n"
        for t in list(p) {
            s += [Fmt.date(t.at, "yyyy-MM-dd"), Fmt.date(t.at, "HH:mm"), String(format: "%.2f", Double(t.fils) / 100), q(t.merchant),
                  q(card(t.card)?.name ?? ""), q(cat(t.cat)?.name ?? "غير مصنّف"), q(t.note)].joined(separator: ",") + "\n"
        }
        return temp("عمليات \(p.title).csv", Data(s.utf8))
    }
    private var stamp: String { Fmt.date(Date(), "yyyy-MM-dd") }
    func wipe() { let p = prefs; book = Book(); book.cats = Defaults.cats; book.prefs.welcomed = p.welcomed; Vault.shared.clear(); save() }

    var report: String {
        let i = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        return "بطاقاتي \(i) | النظام \(UIDevice.current.systemVersion) | عمليات \(txns.count) | بطاقات \(cards.count)\nآخر دفعة: \(prefs.lastPay.map { Fmt.date($0, "yyyy-MM-dd HH:mm") } ?? "-") | آخر رسالة: \(prefs.lastSms.map { Fmt.date($0, "yyyy-MM-dd HH:mm") } ?? "-")\n\(vaultNote)\nآخر عطل: \(UserDefaults.standard.string(forKey: "lastCrash") ?? "-")\n" + Log.all.joined(separator: "\n")
    }
}

/// سجل تشخيص قصير بلا مبالغ ولا أسماء متاجر
enum Log {
    static var all: [String] { UserDefaults.standard.stringArray(forKey: "log") ?? [] }
    static func add(_ s: String) {
        UserDefaults.standard.set(Array(([Fmt.date(Date(), "MM-dd HH:mm:ss") + " " + s] + all).prefix(60)), forKey: "log")
    }
}

enum Defaults {
    static let cats: [Cat] = [
        Cat(name: "بقالة", icon: "basket.fill", color: 0), Cat(name: "دكان", icon: "storefront.fill", color: 1),
        Cat(name: "مطاعم وقهوة", icon: "cup.and.saucer.fill", color: 2), Cat(name: "بترول", icon: "fuelpump.fill", color: 3),
        Cat(name: "أقساط", icon: "calendar.badge.clock", color: 4), Cat(name: "دين", icon: "arrow.left.arrow.right", color: 5),
        Cat(name: "يوسف", icon: "figure.child", color: 6), Cat(name: "فواتير", icon: "doc.text.fill", color: 7),
        Cat(name: "تسوق", icon: "bag.fill", color: 8), Cat(name: "صحة", icon: "cross.case.fill", color: 9),
        Cat(name: "عشوائي", icon: "shuffle", color: 10), Cat(name: "أخرى", icon: "ellipsis", color: 11),
    ]
    static let icons = ["basket.fill", "storefront.fill", "cup.and.saucer.fill", "fork.knife", "fuelpump.fill", "car.fill", "calendar.badge.clock", "arrow.left.arrow.right",
                        "figure.child", "figure.2.and.child.holdinghands", "doc.text.fill", "bolt.fill", "wifi", "phone.fill", "bag.fill", "tshirt.fill", "cross.case.fill", "pills.fill",
                        "house.fill", "wrench.and.screwdriver.fill", "airplane", "gift.fill", "heart.fill", "book.fill", "gamecontroller.fill", "camera.fill", "dumbbell.fill", "banknote.fill", "shuffle", "ellipsis"]
}

/// بيانات وهمية للقطات فقط
enum Demo {
    static func book() -> Book {
        var b = Book(); b.cats = Defaults.cats; b.prefs.welcomed = true; b.prefs.lastPay = Date()
        b.cards = [Card(name: "اليومية", purpose: "البقالة والمشتريات اليومية", color: 0, limit: 300000), Card(name: "الاحتياطية", purpose: "للطوارئ", color: 1),
                   Card(name: "المدفوعات", purpose: "الأقساط والفواتير", color: 2, limit: 200000), Card(name: "السفر", color: 3)]
        let shops: [(String, Int, Int, Int)] = [("Carrefour", 0, 0, 18475), ("دكان الحي", 0, 1, 1250), ("Starbucks", 0, 2, 2600), ("ADNOC", 0, 3, 14000), ("Tabby", 2, 4, 32500),
            ("Lulu", 0, 0, 9630), ("Toys R Us", 0, 6, 8900), ("Etisalat", 2, 7, 38900), ("Zara", 1, 8, 24900), ("Boots", 1, 9, 6475), ("Amazon", 1, 10, 13320), ("Tamara", 2, 4, 21000), ("Jumbo", 3, 8, 45900)]
        for d in 0..<60 { for k in 0..<(d % 3 == 0 ? 2 : 1) {
            let s = shops[(d * 5 + k * 3) % shops.count]
            b.txns.append(Txn(at: Date().addingTimeInterval(-Double(d) * 86400 - Double(k) * 7000 - 600), fils: s.3 + d * 35, merchant: s.0, card: b.cards[s.1].id, cat: d == 0 ? nil : b.cats[s.2].id))
        } }
        return b
    }
}
