import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// ذكاء خارجي يستشيره العقل وقت البحث، بمفتاح صاحبه. يصله السؤال وحده، لا الذاكرة ولا الملفات
struct Friend: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var base: String
    var page: String
    var free: Bool
    var about: String
    var key = ""
    var model = ""
    var on = true

    static let known = [
        Friend(id: "gemini", name: "جيميناي من قوقل", base: "https://generativelanguage.googleapis.com/v1beta/openai", page: "https://aistudio.google.com/apikey", free: true, about: "مجاني بحد يومي، وقوي بالعربي. ابدأ به."),
        Friend(id: "groq", name: "قروك السريع", base: "https://api.groq.com/openai/v1", page: "https://console.groq.com/keys", free: true, about: "مجاني بحد يومي، وسريع جداً."),
        Friend(id: "openrouter", name: "أوبن راوتر", base: "https://openrouter.ai/api/v1", page: "https://openrouter.ai/settings/keys", free: true, about: "مفتاح واحد لنماذج مجانية كثيرة من شركات مختلفة."),
        Friend(id: "venice", name: "فينيس", base: "https://api.venice.ai/api/v1", page: "https://venice.ai/settings/api", free: false, about: "مدفوع برصيد مسبق."),
        Friend(id: "openai", name: "شات جي بي تي", base: "https://api.openai.com/v1", page: "https://platform.openai.com/api-keys", free: false, about: "مدفوع برصيد مسبق، منفصل عن اشتراك التطبيق."),
        Friend(id: "mistral", name: "ميسترال", base: "https://api.mistral.ai/v1", page: "https://console.mistral.ai/api-keys", free: false, about: "مدفوع.")
    ]
}

enum Friends {
    nonisolated(unsafe) static var list: [Friend] = []
    static var active: [Friend] { list.filter { $0.on && !$0.key.isEmpty && !$0.model.isEmpty } }
    private static let session: URLSession = { let c = URLSessionConfiguration.ephemeral; c.timeoutIntervalForRequest = 35; c.timeoutIntervalForResource = 45; return URLSession(configuration: c) }()

    private static func call(_ f: Friend, _ path: String, _ body: [String: Any]?) async throws -> [String: Any] {
        let b = f.base.trimmingCharacters(in: CharacterSet(charactersIn: " /\n"))
        guard let u = URL(string: b + path), u.scheme == "https" else { throw Fail("العنوان يجب أن يبدأ باتصال آمن") }
        var r = URLRequest(url: u); r.setValue("Bearer " + f.key, forHTTPHeaderField: "Authorization"); r.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body { r.httpMethod = "POST"; r.setValue("application/json", forHTTPHeaderField: "Content-Type"); r.httpBody = try JSONSerialization.data(withJSONObject: body) }
        let q = r
        let (d, code): (Data, Int) = try await withCheckedThrowingContinuation { c in
            session.dataTask(with: q) { d, r, e in if let d, let h = r as? HTTPURLResponse { c.resume(returning: (d, h.statusCode)) } else { c.resume(throwing: e ?? Fail("لا رد")) } }.resume()
        }
        switch code {
        case 200: break
        case 401, 403: throw Fail("المفتاح غير صحيح أو غير مفعّل")
        case 400 where String(decoding: d, as: UTF8.self).lowercased().contains("api key"): throw Fail("المفتاح غير صحيح أو غير مفعّل")
        case 402: throw Fail("يحتاج رصيداً مدفوعاً")
        case 429: throw Fail("وصلت للحد المجاني، جرب لاحقاً")
        default: throw Fail("رد غير متوقع (\(code))")
        }
        if let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] { return o }
        throw Fail("رد غير مفهوم")
    }

    static func models(_ f: Friend) async throws -> [String] {
        let o = try await call(f, "/models", nil)
        return ((o["data"] as? [[String: Any]]) ?? []).compactMap { $0["id"] as? String }.map { $0.hasPrefix("models/") ? String($0.dropFirst(7)) : $0 }
    }
    /// الأنسب للأسئلة العامة من قائمة الشركة نفسها، فلا يتعطل إذا تغيرت الأسماء
    static func pick(_ f: Friend, _ all: [String]) -> String? {
        let skip = ["embed", "image", "tts", "audio", "whisper", "guard", "live", "vision", "video", "moderation", "transcribe", "realtime", "ocr", "rerank", "uncensored", "coder", "code", "robot", "computer", "search", "instruct-0", "veo", "imagen", "aqa", "dall", "sora", "safeguard", "content-safety", "lyria", "omni"]
        var l = all.filter { m in !skip.contains { m.lowercased().contains($0) } }
        if f.id == "openrouter" { l = l.filter { $0.hasSuffix(":free") } }
        let want: [String]
        switch f.id {
        case "gemini": want = ["^gemini-[0-9.]+-flash$", "^gemini-.*flash", "^gemini"]
        case "groq": want = ["gpt-oss-120b", "qwen", "llama-3.3", "gpt-oss"]
        case "openrouter": want = ["gpt-oss-120b", "deepseek", "qwen", "gemma", "llama", "nemotron"]
        case "venice": want = ["glm", "qwen", "deepseek", "llama"]
        case "openai": want = ["^gpt-[0-9.]+-mini$", "^gpt-.*mini", "^gpt-"]
        case "mistral": want = ["mistral-medium-latest", "mistral-small-latest", "mistral-large-latest"]
        default: want = ["latest", "chat", "instruct"]
        }
        for w in want {
            let hit = l.filter { $0.range(of: w, options: .regularExpression) != nil }.sorted { $0.compare($1, options: .numeric) == .orderedDescending }
            if let h = hit.first { return h }
        }
        return f.id == "openrouter" ? "openrouter/free" : l.first
    }

    static func ask(_ f: Friend, _ q: String) async throws -> String {
        let sys = "أجب بالعربية باختصار ودقة، في أقل من 150 كلمة. ابدأ بالجواب. اذكر التاريخ الذي تعود إليه معلومتك إذا كانت مما يتغير. إذا لم تكن متأكداً فقل ذلك ولا تخترع."
        let o = try await call(f, "/chat/completions", ["model": f.model, "messages": [["role": "system", "content": sys], ["role": "user", "content": q]]])
        let m = ((o["choices"] as? [[String: Any]])?.first?["message"] as? [String: Any])?["content"] as? String ?? ""
        let t = m.replacingOccurrences(of: "(?s)<think>.*?</think>", with: "", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { throw Fail("رد فارغ") }
        return Arabic.digits(t)
    }
    /// يسأل حتى أربعة معاً، ومن يتعطل لا يعطل غيره
    static func consult(_ q: String) async -> (views: [(Friend, String)], log: String) {
        let l = Array(active.prefix(4)); if l.isEmpty { return ([], "") }
        return await withTaskGroup(of: (Int, String?, String).self) { g in
            for (i, f) in l.enumerated() { g.addTask { do { return (i, try await ask(f, q), "") } catch { return (i, nil, error.localizedDescription) } } }
            var v: [(Int, String)] = [], log = ""
            for await (i, t, e) in g { if let t { v.append((i, t)); log += "\(l[i].name): \(t.count)\n" } else { log += "\(l[i].name): \(e)\n" } }
            return (v.sorted { $0.0 < $1.0 }.map { (l[$0.0], $0.1) }, log)
        }
    }
}
