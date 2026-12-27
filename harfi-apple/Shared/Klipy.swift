import Foundation

/// مقاطع الإنترنت من كليبي. لا تعمل إلا بعد أن يلصق المستخدم رمزه، ولا تُرسل إلا كلمة البحث.
enum Klipy {
    static var key: String? {
        get { UserDefaults.standard.string(forKey: "klipyKey") }
        set { UserDefaults.standard.set(newValue, forKey: "klipyKey") }
    }
    static func looksLikeKey(_ s: String) -> Bool { s.range(of: "^[A-Za-z0-9_-]{16,128}$", options: .regularExpression) != nil }

    enum Failure: Error { case badKey, busy, offline }

    static func url(_ q: String, page: Int, key: String) -> URL? {
        var c = URLComponents(string: "https://api.klipy.com/api/v1/\(key)/gifs/\(q.isEmpty ? "trending" : "search")")
        c?.queryItems = [URLQueryItem(name: "page", value: "\(page)"), URLQueryItem(name: "per_page", value: "24"), URLQueryItem(name: "content_filter", value: "high")]
            + (q.isEmpty ? [] : [URLQueryItem(name: "q", value: english(q))])
        return c?.url
    }
    static func parse(_ d: Data) -> (items: [GifItem], more: Bool) {
        let root = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any]
        let box = root?["data"] as? [String: Any]
        let list = box?["data"] as? [[String: Any]] ?? root?["data"] as? [[String: Any]] ?? []
        let items: [GifItem] = list.compactMap { e in
            guard e["type"] as? String != "ad", let f = e["file"] as? [String: Any] else { return nil }
            func gif(_ sizes: [String]) -> URL? {
                for s in sizes {
                    if let u = ((f[s] as? [String: Any])?["gif"] as? [String: Any])?["url"] as? String, let x = URL(string: u), x.scheme == "https" { return x }
                }
                return nil
            }
            guard let small = gif(["sm", "xs", "md", "hd"]), let full = gif(["md", "sm", "hd", "xs"]) else { return nil }
            var g = GifItem(f: small.absoluteString, t: e["title"] as? String ?? "")
            g.thumb = small
            g.remote = full
            return g
        }
        return (items, box?["has_next"] as? Bool ?? false)
    }
    static func load(_ q: String, page: Int) async throws -> (items: [GifItem], more: Bool) {
        guard let key, let u = url(q, page: page, key: key) else { throw Failure.badKey }
        let r: (Data, URLResponse)
        do { r = try await URLSession.shared.data(for: URLRequest(url: u, timeoutInterval: 15)) } catch { throw Failure.offline }
        let code = (r.1 as? HTTPURLResponse)?.statusCode ?? 0
        if code == 429 { throw Failure.busy }
        if [400, 401, 403, 404].contains(code) { throw Failure.badKey }
        guard code == 200 else { throw Failure.offline }
        return parse(r.0)
    }

    private static let words: [String: String] = [
        "ضحك": "laughing", "يضحك": "laughing", "ضحكه": "laughing", "ههه": "laughing", "هههه": "laughing", "ههههه": "laughing", "مضحك": "funny", "نكته": "funny", "سمايل": "smile", "ابتسامه": "smile", "يبتسم": "smile",
        "حزين": "sad", "حزن": "sad", "بكي": "crying", "يبكي": "crying", "بكاء": "crying", "دموع": "crying", "زعلان": "upset", "زعل": "upset", "معصب": "angry", "غضب": "angry", "عصبي": "angry",
        "حب": "love", "احبك": "i love you", "قلب": "heart", "بوسه": "kiss", "حضن": "hug", "وحشتني": "miss you", "ورد": "flowers", "ورده": "rose",
        "مبروك": "congratulations", "تهنئه": "congratulations", "شكرا": "thank you", "تصفيق": "applause", "ممتاز": "great job", "تمام": "ok", "موافق": "yes", "نعم": "yes", "لا": "no", "ايوه": "yes",
        "صباح الخير": "good morning", "مساء الخير": "good evening", "تصبح علي خير": "good night", "نوم": "sleepy", "نعسان": "sleepy", "تعبان": "tired", "جوعان": "hungry", "اكل": "food", "قهوه": "coffee", "شاي": "tea",
        "قطه": "cat", "قطط": "cat", "كلب": "dog", "قرد": "monkey", "حصان": "horse", "جمل": "camel", "صقر": "falcon", "طفل": "baby", "اطفال": "kids", "رقص": "dance", "يرقص": "dance",
        "صدمه": "shocked", "مصدوم": "shocked", "مندهش": "surprised", "خوف": "scared", "خايف": "scared", "تفكير": "thinking", "محتار": "confused", "ممل": "bored", "ملل": "bored", "انتظار": "waiting", "انتظر": "waiting",
        "شغل": "work", "دوام": "work", "اجتماع": "meeting", "كمبيوتر": "computer", "فلوس": "money", "سياره": "car", "سفر": "travel", "كره": "football", "هدف": "goal", "فوز": "winning", "عيد ميلاد": "happy birthday", "عيد": "celebration", "حفله": "party", "احتفال": "celebration",
        "مرحبا": "hello", "هلا": "hello", "السلام عليكم": "hello", "مع السلامه": "bye", "باي": "bye", "اسف": "sorry", "سوري": "sorry", "رائع": "awesome", "نار": "fire", "مطر": "rain", "شمس": "sun", "رمضان": "ramadan", "الامارات": "uae", "دبي": "dubai",
    ]
    static func english(_ q: String) -> String {
        let n = Emoji.norm(q).trimmingCharacters(in: .whitespaces)
        if let w = words[n] { return w }
        let parts = n.split(separator: " ").map { words[String($0)] }
        return parts.isEmpty || parts.contains(where: { $0 == nil }) ? q : parts.compactMap { $0 }.joined(separator: " ")
    }
}
