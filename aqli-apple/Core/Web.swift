import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

extension String {
    var entities: String {
        var s = self
        for (a, b) in ["&nbsp;": " ", "&quot;": "\"", "&#39;": "'", "&apos;": "'", "&lt;": "<", "&gt;": ">", "&laquo;": "«", "&raquo;": "»", "&ndash;": "-", "&mdash;": "-", "&hellip;": "..."] { s = s.replacingOccurrences(of: a, with: b) }
        if s.contains("&#"), let r = try? NSRegularExpression(pattern: "&#(x?)([0-9a-fA-F]{1,6});") {
            for m in r.matches(in: s, range: NSRange(s.startIndex..., in: s)).reversed() {
                guard let w = Range(m.range, in: s), let h = Range(m.range(at: 1), in: s), let n = Range(m.range(at: 2), in: s) else { continue }
                if let v = UInt32(s[n], radix: s[h].isEmpty ? 10 : 16), let u = Unicode.Scalar(v) { s.replaceSubrange(w, with: String(Character(u))) }
            }
        }
        return s.replacingOccurrences(of: "&amp;", with: "&")
    }
    func all(_ pattern: String) -> [[String]] {
        guard let r = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators, .caseInsensitive]) else { return [] }
        return r.matches(in: self, range: NSRange(startIndex..., in: self)).map { m in (0..<m.numberOfRanges).map { Range(m.range(at: $0), in: self).map { String(self[$0]) } ?? "" } }
    }
    var plain: String {
        replacingOccurrences(of: "<!\\[CDATA\\[|\\]\\]>", with: "", options: .regularExpression).replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression).entities
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// بحث مباشر من الجهاز بلا حساب ولا مفتاح. لا يعمل إلا بطلب المستخدم
enum Web {
    struct Hit: Codable, Equatable { var title: String; var url: String; var text: String; var date = "" }
    struct Found { var hits: [Hit]; var notes: String; var log: String }

    private static let agent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Mobile/15E148 Safari/604.1"
    private static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral; c.timeoutIntervalForRequest = 12; c.timeoutIntervalForResource = 20; c.httpCookieStorage = nil
        return URLSession(configuration: c)
    }()

    /// متصفح داخلي يوفره التطبيق لصفحات لا تظهر إلا فيه
    nonisolated(unsafe) static var render: ((String) async -> String?)?

    static func get(_ s: String) async throws -> String {
        guard let u = URL(string: s), ["http", "https"].contains(u.scheme ?? "") else { throw Fail("رابط غير صالح") }
        var q = URLRequest(url: u); q.setValue(agent, forHTTPHeaderField: "User-Agent"); q.setValue("ar,en;q=0.7", forHTTPHeaderField: "Accept-Language")
        let (d, r): (Data, URLResponse) = try await withCheckedThrowingContinuation { c in
            session.dataTask(with: q) { d, r, e in if let d, let r { c.resume(returning: (d, r)) } else { c.resume(throwing: e ?? Fail("لا رد")) } }.resume()
        }
        let code = (r as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else { throw Fail("رد \(code)") }
        guard !(r.mimeType ?? "").contains("pdf"), d.count < 6_000_000 else { throw Fail("ليس صفحة") }
        return String(decoding: d, as: UTF8.self)
    }
    static func enc(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "" }

    static func bing(_ q: String) async throws -> [Hit] {
        rss(try await get("https://www.bing.com/search?format=rss&setlang=ar&cc=AE&q=" + enc(q)))
    }
    static func news(_ q: String) async throws -> [Hit] {
        let u = "https://news.google.com/rss/search?hl=ar&gl=AE&ceid=AE:ar&q=" + enc(q)
        var d = try? await get(u)
        if d == nil { try? await Task.sleep(nanoseconds: 1_500_000_000); d = try await get(u) } // رفض مؤقت أحياناً
        return rss(d ?? "").map { var h = $0; h.text = ""; return h }
    }
    static func bingPage(_ q: String) async throws -> [Hit] {
        let h = try await get("https://www.bing.com/search?setlang=ar&q=" + enc(q))
        return h.components(separatedBy: "<li class=\"b_algo\"").dropFirst().compactMap { b in
            guard let m = b.all("<h2[^>]*>.*?<a[^>]*href=\"([^\"]+)\"[^>]*>(.*?)</a>").first else { return nil }
            var u = m[1].entities
            if let c = u.all("[?&]u=a1([^&]+)").first?[1] {
                var x = c.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/"); while x.count % 4 != 0 { x += "=" }
                if let d = Data(base64Encoded: x) { u = String(decoding: d, as: UTF8.self) }
            }
            guard u.hasPrefix("http") else { return nil }
            return Hit(title: m[2].plain, url: u, text: b.all("<p[^>]*>(.*?)</p>").first?[1].plain ?? "")
        }
    }
    static func rss(_ x: String) -> [Hit] {
        x.all("<item>(.*?)</item>").compactMap { m in
            func f(_ t: String) -> String { m[1].all("<\(t)[^>]*>(.*?)</\(t)>").first?[1] ?? "" }
            var u = f("link").plain
            if let r = u.all("[?&]url=([^&]+)").first?[1].removingPercentEncoding, r.hasPrefix("http") { u = r }
            let h = Hit(title: f("title").plain, url: u, text: f("description").entities.plain, date: f("pubDate"))
            return h.url.hasPrefix("http") && !h.title.isEmpty ? h : nil
        }
    }
    static func duck(_ q: String) async throws -> [Hit] {
        duckParse(try await get("https://html.duckduckgo.com/html/?kl=xa-ar&q=" + enc(q)))
    }
    /// متجر أبل: برامج الآيفون بأسمائها وأسعارها
    static func store(_ q: String) async throws -> [Hit] {
        let d = try await get("https://itunes.apple.com/search?entity=software&country=ae&limit=5&term=" + enc(q))
        let l = (try JSONSerialization.jsonObject(with: Data(d.utf8)) as? [String: Any])?["results"] as? [[String: Any]] ?? []
        return l.compactMap { x in
            guard let n = x["trackName"] as? String, let u = x["trackViewUrl"] as? String else { return nil }
            let star = (x["averageUserRating"] as? Double).map { String(format: "، تقييمه %.1f", $0) } ?? ""
            return Hit(title: n + " (متجر أبل)", url: u.components(separatedBy: "?")[0], text: "\(x["formattedPrice"] as? String ?? "")\(star). " + String((x["description"] as? String ?? "").prefix(220)))
        }
    }
    static func site(_ u: String) -> String { (URL(string: u)?.host ?? u).replacingOccurrences(of: "www.", with: "") }
    /// «الاسم | الرابط | الوصف | السعر» من أجوبة الذكاءات، وما اتفق عليه أكثر من واحد أولاً
    static func named(_ views: [String]) -> [Hit] {
        var out: [Hit] = [], votes: [String: Int] = [:]
        for v in views { for l in v.replacingOccurrences(of: "\\[[^\\]]*\\]\\((https?://[^)\\s]+)\\)", with: "$1", options: .regularExpression).components(separatedBy: "\n") {
            let p = l.components(separatedBy: "|").map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " *-•\t[]()").union(.decimalDigits.subtracting(CharacterSet(charactersIn: "0123456789")))) }.filter { !$0.isEmpty }
            guard p.count >= 3, let i = p.firstIndex(where: { $0.contains(".") && $0.range(of: "^(https?://)?[A-Za-z0-9.-]+\\.[A-Za-z]{2,}(/\\S*)?$", options: .regularExpression) != nil }), i > 0 else { continue }
            let u = p[i].hasPrefix("http") ? p[i].replacingOccurrences(of: "http://", with: "https://") : "https://" + p[i], s = site(u)
            votes[s, default: 0] += 1
            if !out.contains(where: { site($0.url) == s }) { out.append(Hit(title: p[i - 1].replacingOccurrences(of: "^[0-9]+[.)\\-] *", with: "", options: .regularExpression), url: u, text: p[(i + 1)...].joined(separator: "، "))) }
        } }
        return out.enumerated().sorted { (votes[site($0.element.url)]!, -$0.offset) > (votes[site($1.element.url)]!, -$1.offset) }.map(\.element)
    }
    /// الروابط التي تفتح فعلاً
    static func alive(_ l: [Hit]) async -> [Hit] {
        let l = Array(l.prefix(12)); if l.isEmpty { return [] }
        let good = await withTaskGroup(of: (Int, Bool).self) { g -> Set<Int> in
            for (i, h) in l.enumerated() { g.addTask {
                guard let u = URL(string: h.url) else { return (i, false) }
                var r = URLRequest(url: u, timeoutInterval: 9); r.setValue(agent, forHTTPHeaderField: "User-Agent"); let q = r
                // 401 و403 تعني أن الموقع موجود ويمنع الزيارة الآلية
                let c: Int = await withCheckedContinuation { c in session.dataTask(with: q) { _, r, _ in c.resume(returning: (r as? HTTPURLResponse)?.statusCode ?? 0) }.resume() }
                return (i, (200..<400).contains(c) || [401, 403, 405, 429].contains(c))
            } }
            var s: Set<Int> = []; for await (i, ok) in g where ok { s.insert(i) }; return s
        }
        return l.indices.filter(good.contains).prefix(8).map { l[$0] }
    }
    private static func duckParse(_ h: String) -> [Hit] {
        let snips = h.all("class=\"result__snippet\"[^>]*>(.*?)</a>").map { $0[1].plain }
        return h.all("class=\"result__a\"[^>]*href=\"([^\"]+)\"[^>]*>(.*?)</a>").enumerated().compactMap { i, m in
            var u = m[1].entities
            if let r = u.all("uddg=([^&]+)").first?[1].removingPercentEncoding { u = r }
            guard u.hasPrefix("http"), !u.contains("duckduckgo.com/y.js") else { return nil }
            return Hit(title: m[2].plain, url: u, text: i < snips.count ? snips[i] : "")
        }
    }
    static func wiki(_ q: String) async throws -> [Hit] {
        let j = try await get("https://ar.wikipedia.org/w/api.php?action=query&format=json&generator=search&gsrlimit=3&prop=extracts&exintro=1&explaintext=1&gsrsearch=" + enc(q))
        guard let o = try JSONSerialization.jsonObject(with: Data(j.utf8)) as? [String: Any], let p = (o["query"] as? [String: Any])?["pages"] as? [String: [String: Any]] else { return [] }
        return p.values.sorted { ($0["index"] as? Int ?? 9) < ($1["index"] as? Int ?? 9) }.compactMap {
            guard let t = $0["title"] as? String, let x = $0["extract"] as? String, !x.isEmpty else { return nil }
            return Hit(title: t + " (ويكيبيديا)", url: "https://ar.wikipedia.org/wiki/" + enc(t), text: String(x.prefix(900)))
        }
    }

    /// فقرات الصفحة المفيدة فقط
    static func page(_ html: String) -> String {
        let h = html.replacingOccurrences(of: "(?is)<(script|style|noscript|svg|nav|footer|header|form|aside)\\b.*?</\\1>", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "(?is)<!--.*?-->", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "(?i)</?(p|div|li|h[1-6]|br|tr|section|article|td)\\b[^>]*>", with: "\n", options: .regularExpression)
            .replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression).entities
        var seen = Set<String>()
        return h.components(separatedBy: "\n").map { $0.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces) }
            .filter { $0.count > 45 && $0.count < 3000 && seen.insert($0).inserted }.joined(separator: "\n")
    }

    private static let rfc: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"; return f }()
    private static func stamp(_ s: String) -> Date { rfc.date(from: s) ?? .distantPast }
    private static func day(_ s: String) -> String { rfc.date(from: s).map { Talk.today($0) } ?? s }

    /// 3 رسمي، 2 موثوق، 1 عادي، 0 محتوى مستخدمين
    static func trust(_ url: String) -> Int {
        guard let h = URL(string: url)?.host?.lowercased() else { return 1 }
        func any(_ l: [String]) -> Bool { l.contains { h == $0 || h.hasSuffix("." + $0) } }
        if h.range(of: "(^|\\.)(gov|edu|ac|mil)(\\.[a-z]{2})?$", options: .regularExpression) != nil || any(["u.ae", "wam.ae", "tamm.abudhabi", "dubaipolice.gov.ae", "schs.ae", "who.int", "un.org", "unicef.org", "unesco.org", "worldbank.org", "imf.org", "europa.eu", "apple.com", "microsoft.com", "realmadrid.com", "fifa.com", "uefa.com"]) { return 3 }
        if any(["wikipedia.org", "britannica.com", "reuters.com", "apnews.com", "afp.com", "bbc.com", "bbc.co.uk", "aljazeera.net", "aljazeera.com", "skynewsarabia.com", "alarabiya.net", "aawsat.com", "alkhaleej.ae", "albayan.ae", "emaratalyoum.com", "alittihad.ae", "aletihad.ae", "thenationalnews.com", "gulfnews.com", "khaleejtimes.com", "cnn.com", "nytimes.com", "ft.com", "bloomberg.com", "mayoclinic.org", "nhs.uk", "medlineplus.gov", "msdmanuals.com", "nature.com", "sciencedirect.com", "nationalgeographic.com", "theverge.com", "gsmarena.com", "islamweb.net", "almaany.com", "kooora.com"]) { return 2 }
        if any(["facebook.com", "x.com", "twitter.com", "tiktok.com", "instagram.com", "pinterest.com", "quora.com", "reddit.com", "youtube.com", "blogspot.com", "ejaba.com", "telegram.me", "t.me", "threads.net", "snapchat.com", "scribd.com"]) { return 0 }
        return 1
    }

    static func isNews(_ q: String) -> Bool { !Set(Arabic.words(q)).isDisjoint(with: ["خبر", "اخبار", "اليوم", "امس", "عاجل", "اخر", "احدث", "جديد", "نتيجه", "مباراه", "سعر", "اسعار", "الان", "حاليا", "الحالي", "الحاليه", "حالي", "news", "latest"]) }

    static let vague = Set(Arabic.terms("مجاني مجانية مجانا موقع مواقع أداة أدوات برنامج برامج تطبيق تطبيقات أفضل رابط روابط بدون اونلاين تحميل تنزيل free online best top tool tools app apps website websites site software download downloader no without"))
    static func search(_ q: String, budget: Int = 6500, also: String = "", wide: Bool = false) async -> Found {
        var log = "البحث: \(q)\n", hits: [Hit] = []
        func add(_ name: String, _ f: () async throws -> [Hit]) async {
            do { let h = try await f(); log += "\(name): \(h.count)\n"; for x in h where !hits.contains(where: { $0.url == x.url }) { hits.append(x) } }
            catch { log += "\(name): \(error.localizedDescription)\n" }
        }
        let all = Set(Arabic.terms(q + " " + also)), core = all.subtracting(Arabic.terms("آخر أخبار الأخبار خبر اليوم الآن حاليا الحالي الحالية أحدث جديد الجديد latest news today"))
        // كلمات عامة لا تدل على الموضوع: «مجاني» وحدها تجلب مواقع ألعاب
        let sharp = wide ? core.subtracting(vague) : core
        let want = sharp.isEmpty ? (core.isEmpty ? all : core) : sharp
        // نتيجة لا تشترك مع السؤال بكلمة واحدة على الأقل لا تفيد
        var vouched = Set<String>()
        func tidy() { hits = hits.filter { h in vouched.contains(h.url) || want.intersection(Arabic.terms(h.title + " " + h.text)).count >= (wide ? (want.count > 2 ? 2 : 1) : want.count > 4 ? 3 : want.count > 2 ? 2 : 1) } }
        // الرسوم والأنظمة من الجهات الحكومية أولاً
        let w = Set(Arabic.words(q)), rule = !w.isDisjoint(with: ["رسوم", "شروط", "قانون", "غرامه", "مخالفه", "مخالفات", "تجديد", "تاشيره", "اقامه", "رخصه", "وثائق", "مستندات", "هويه", "جواز", "ترخيص", "لائحه"])
        let abroad = !w.isDisjoint(with: ["السعوديه", "قطر", "الكويت", "البحرين", "عمان", "مصر", "الاردن", "المغرب", "امريكا", "بريطانيا"])
        if !wide { // المحرك أولاً، ونتائجه مرتبة بالمعنى ولو كانت بلغة أخرى
            await add("المحرك") { let l = try await Seek.fetch(q, top: 8); vouched = Set(l.map(\.url)); return l }
        }
        if !also.isEmpty {
            await add("بنق عالمي") { Array(rss(try await get("https://www.bing.com/search?format=rss&setlang=en&q=" + enc(also))).prefix(6)) }; tidy()
            if hits.count < 3 { await add("دك عالمي") { Array(try await duck(also).prefix(6)) }; tidy() }
        }
        if wide, !Set(Arabic.words(q)).isDisjoint(with: ["تطبيق", "تطبيقات", "برنامج", "برامج", "ايفون", "ايباد", "app"]) { await add("متجر أبل") { try await store(also.isEmpty ? q : also) } }
        if rule, !abroad, !wide { await add("جهات رسمية") { Array(try await bing(q + " (site:gov.ae OR site:u.ae)").filter { trust($0.url) == 3 }.prefix(4)) }; tidy() }
        if hits.count < 4 { await add("بنق") { Array(try await bing(q).prefix(5)) }; tidy() }
        if hits.count < 3 { await add("بنق 2") { Array(try await bingPage(q).prefix(5)) }; tidy() }
        if hits.count < 3 { await add("دك") { Array(try await duck(q).prefix(5)) }; tidy() }
        if isNews(q) || hits.count < 2 { await add("أخبار") { Array(try await news(q).prefix(20).sorted { stamp($0.date) > stamp($1.date) }.prefix(6)) }; tidy() }
        if hits.count < 2 || (!isNews(q) && !hits.contains { trust($0.url) >= 2 }) { await add("ويكيبيديا") { try await wiki(q) }; tidy() }
        // على الجهاز: متصفح حقيقي إذا لم تكف النتائج
        if hits.count < 3, let r = render {
            await add("دك بالمتصفح") { Array(duckParse(await r("https://html.duckduckgo.com/html/?q=" + enc(also.isEmpty ? q : also)) ?? "").prefix(6)) }; tidy()
        }
        // الموثوق أولاً، مع بقاء ترتيب الصلة داخل كل درجة
        let sure = hits.filter { trust($0.url) > 0 }; if sure.count >= 2, !wide { hits = sure }
        var rank: [(Hit, Double)] = []
        for (i, h) in hits.enumerated() {
            let match = Double(want.intersection(Arabic.terms(h.title + " " + h.text)).count) / Double(max(1, want.count))
            // في الأسئلة عن الآن: الخبر المؤرخ يتقدم على الصفحات العامة
            let fresh: Double = isNews(q) ? (h.date.isEmpty ? -2 : Date().timeIntervalSince(stamp(h.date)) < 60 * 86400 ? 4 : 0) : 0
            let score: Double = Double(trust(h.url)) * (wide ? 0.3 : 2.5) - Double(i) * 0.8 + match * 3 + fresh
            rank.append((h, score))
        }
        rank.sort { $0.1 > $1.1 }
        hits = rank.prefix(9).map { $0.0 }
        // نقرأ أول 3 صفحات معاً ونأخذ أقرب المقاطع
        let pages = await withTaskGroup(of: (Int, String).self) { g -> [Int: String] in
            let pick = hits.enumerated().filter { render != nil || !$0.element.url.contains("news.google.com") }.prefix(4)
            for (i, h) in pick { g.addTask {
                var t = h.url.contains("news.google.com") ? "" : (try? await get(h.url)).map(page) ?? ""
                if t.count < 300, let r = render, let x = await r(h.url) { t = page(x) }
                return (i, t)
            } }
            var o: [Int: String] = [:]; for await (i, t) in g { o[i] = t }; return o
        }
        var notes = "", left = budget
        for (i, h) in hits.enumerated() {
            let mark: String = ["", "", "(مصدر موثوق) ", "(مصدر رسمي) "][trust(h.url)]
            var t = "[\(i + 1)] \(mark)\(h.title)"
            if !h.date.isEmpty { t += " — \(day(h.date))" }
            if !h.text.isEmpty { t += "\n" + String(h.text.prefix(500)) }
            if let p = pages[i], !p.isEmpty {
                let c = Chunks.cut(p, size: 600)
                let best = Index(c).find(q + " " + h.title, top: 3, cover: 0.15).map(\.at).sorted()
                t += "\n" + (best.isEmpty ? Array(c.prefix(1)) : best.map { c[$0] }).joined(separator: "\n")
            }
            log += "[\(i + 1)] \(h.url) \(pages[i]?.count ?? 0)\n"
            guard t.count < left else { notes += String(t.prefix(max(0, left))); break }
            notes += t + "\n\n"; left -= t.count
        }
        return Found(hits: hits, notes: notes.trimmingCharacters(in: .whitespacesAndNewlines), log: log)
    }
}
