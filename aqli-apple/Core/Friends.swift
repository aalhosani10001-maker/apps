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

    var group: String? = nil
    /// الأدق عنده، لزر «اسأل الأقوى»
    var best: String? = nil

    static let groups = ["أمريكية", "صينية", "كورية", "أوروبية", "أضفتها أنت"]
    static let known: [Friend] = [
        Friend(id: "gemini", name: "جيميناي من قوقل", base: "https://generativelanguage.googleapis.com/v1beta/openai", page: "https://aistudio.google.com/apikey", free: true, about: "مجاني بحد يومي، وقوي بالعربي. ابدأ به.", group: "أمريكية"),
        Friend(id: "groq", name: "قروك السريع", base: "https://api.groq.com/openai/v1", page: "https://console.groq.com/keys", free: true, about: "مجاني بحد يومي، وسريع جداً.", group: "أمريكية"),
        Friend(id: "openrouter", name: "أوبن راوتر", base: "https://openrouter.ai/api/v1", page: "https://openrouter.ai/settings/keys", free: true, about: "مفتاح واحد لنماذج مجانية كثيرة، منها صينية.", group: "أمريكية"),
        Friend(id: "openai", name: "شات جي بي تي", base: "https://api.openai.com/v1", page: "https://platform.openai.com/api-keys", free: false, about: "مدفوع برصيد مسبق، منفصل عن اشتراك التطبيق.", group: "أمريكية"),
        Friend(id: "claude", name: "كلود", base: "https://api.anthropic.com/v1", page: "https://platform.claude.com/settings/keys", free: false, about: "مدفوع برصيد مسبق، منفصل عن اشتراك التطبيق.", group: "أمريكية"),
        Friend(id: "xai", name: "جروك من إكس", base: "https://api.x.ai/v1", page: "https://console.x.ai", free: false, about: "مدفوع برصيد مسبق.", group: "أمريكية"),
        Friend(id: "venice", name: "فينيس", base: "https://api.venice.ai/api/v1", page: "https://venice.ai/settings/api", free: false, about: "مدفوع برصيد مسبق.", group: "أمريكية"),
        Friend(id: "zai", name: "جي إل إم", base: "https://api.z.ai/api/paas/v4", page: "https://z.ai/manage-apikey/apikey-list", free: true, about: "نماذجه الخفيفة مجانية. أسهل بداية مع الصينية.", group: "صينية"),
        Friend(id: "qwen", name: "كوين من علي بابا", base: "https://dashscope-intl.aliyuncs.com/compatible-mode/v1", page: "https://modelstudio.console.alibabacloud.com/?tab=model#/api-key", free: false, about: "حصة تجربة للجديد من منطقة سنغافورة، ثم مدفوع.", group: "صينية"),
        Friend(id: "deepseek", name: "ديب سيك", base: "https://api.deepseek.com/v1", page: "https://platform.deepseek.com/api_keys", free: false, about: "مدفوع ورخيص جداً، وقوي في التحليل.", group: "صينية"),
        Friend(id: "kimi", name: "كيمي", base: "https://api.moonshot.ai/v1", page: "https://platform.moonshot.ai/console/api-keys", free: false, about: "مدفوع، وقوي في النصوص الطويلة.", group: "صينية"),
        Friend(id: "minimax", name: "ميني ماكس", base: "https://api.minimax.io/v1", page: "https://platform.minimax.io/user-center/basic-information/interface-key", free: false, about: "مدفوع.", group: "صينية"),
        Friend(id: "stepfun", name: "ستيب فن", base: "https://api.stepfun.ai/v1", page: "https://platform.stepfun.ai", free: false, about: "مدفوع.", group: "صينية"),
        Friend(id: "seed", name: "سيد من بايت دانس", base: "https://ark.ap-southeast.bytepluses.com/api/v3", page: "https://console.byteplus.com/ark/region:ark+ap-southeast-1/apikey", free: false, about: "من شركة تيك توك. فعّل النموذج في صفحتهم أولاً.", group: "صينية"),
        Friend(id: "hunyuan", name: "هون يوان من تينسنت", base: "https://api.hunyuan.cloud.tencent.com/v1", page: "https://console.cloud.tencent.com/hunyuan/api-key", free: false, about: "قد يطلب توثيقاً لا يتوفر خارج الصين.", group: "صينية"),
        Friend(id: "ernie", name: "إيرني من بايدو", base: "https://qianfan.baidubce.com/v2", page: "https://console.bce.baidu.com/iam/#/iam/apikey/list", free: false, about: "التسجيل المباشر يطلب رقماً صينياً في الغالب.", group: "صينية"),
        Friend(id: "silicon", name: "سيليكون فلو", base: "https://api.siliconflow.com/v1", page: "https://cloud.siliconflow.com/account/ak", free: false, about: "مفتاح واحد لنماذج صينية كثيرة.", group: "صينية"),
        Friend(id: "exaone", name: "إكساون من إل جي", base: "https://api.exaone.ai/v1", page: "https://docs.exaone.ai", free: true, about: "مجاني حالياً، والمفتاح يتجدد كل 30 يوماً. يركز على الكوري والإنجليزي.", group: "كورية"),
        Friend(id: "upstage", name: "سولار من أبستيج", base: "https://api.upstage.ai/v1", page: "https://console.upstage.ai/api-keys", free: false, about: "رصيد تجربة للجديد، ثم مدفوع.", group: "كورية"),
        Friend(id: "mistral", name: "ميسترال الفرنسي", base: "https://api.mistral.ai/v1", page: "https://console.mistral.ai/api-keys", free: false, about: "مدفوع.", group: "أوروبية")
    ]
}

/// يوقف الاتصال إذا ضغط «أوقف»
private final class Hold: @unchecked Sendable {
    private let l = NSLock(); private var t: URLSessionTask?, off = false
    func set(_ x: URLSessionTask) { l.lock(); t = x; let o = off; l.unlock(); if o { x.cancel() } }
    func stop() { l.lock(); off = true; let x = t; l.unlock(); x?.cancel() }
}

enum Friends {
    nonisolated(unsafe) static var list: [Friend] = []
    static var active: [Friend] { list.filter { $0.on && !$0.key.isEmpty && !$0.model.isEmpty } }
    private static let session: URLSession = { let c = URLSessionConfiguration.ephemeral; c.timeoutIntervalForRequest = 35; c.timeoutIntervalForResource = 45; return URLSession(configuration: c) }()
    /// النماذج الكبيرة تفكر قبل أن ترد
    private static let patient: URLSession = { let c = URLSessionConfiguration.ephemeral; c.timeoutIntervalForRequest = 180; c.timeoutIntervalForResource = 200; return URLSession(configuration: c) }()

    private static func call(_ f: Friend, _ path: String, _ body: [String: Any]?, slow: Bool = false) async throws -> [String: Any] {
        let b = f.base.trimmingCharacters(in: CharacterSet(charactersIn: " /\n"))
        guard let u = URL(string: b + path), u.scheme == "https" else { throw Fail("العنوان يجب أن يبدأ باتصال آمن") }
        var r = URLRequest(url: u); r.setValue("Bearer " + f.key, forHTTPHeaderField: "Authorization"); r.setValue("application/json", forHTTPHeaderField: "Accept")
        if f.id == "claude" { r.setValue(f.key, forHTTPHeaderField: "x-api-key"); r.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version") }
        if let body { r.httpMethod = "POST"; r.setValue("application/json", forHTTPHeaderField: "Content-Type"); r.httpBody = try JSONSerialization.data(withJSONObject: body) }
        let q = r
        let hold = Hold()
        let (d, code): (Data, Int) = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { c in
                let t = (slow ? patient : session).dataTask(with: q) { d, r, e in if let d, let h = r as? HTTPURLResponse { c.resume(returning: (d, h.statusCode)) } else { c.resume(throwing: (e as? URLError)?.code == .timedOut ? Fail("تأخر في الرد") : e ?? Fail("لا رد")) } }
                hold.set(t); t.resume()
            }
        } onCancel: { hold.stop() }
        switch code {
        case 200: break
        case 401, 403: throw Fail("المفتاح غير صحيح أو غير مفعّل")
        case 400 where String(decoding: d, as: UTF8.self).lowercased().contains("api key"): throw Fail("المفتاح غير صحيح أو غير مفعّل")
        case 400, 404 where String(decoding: d, as: UTF8.self).lowercased().contains("model"): throw Fail("النموذج غير متاح لهذا الحساب")
        case 402: throw Fail("يحتاج رصيداً مدفوعاً")
        case 429: throw Fail("وصلت للحد المجاني، جرب لاحقاً")
        default: throw Fail("رد غير متوقع (\(code))")
        }
        if let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
            // بعض الشركات ترد بنجاح وفي داخله رفض
            if let b = o["base_resp"] as? [String: Any], let n = b["status_code"] as? Int, n != 0 { throw Fail(n == 1004 || n == 2049 ? "المفتاح غير صحيح أو غير مفعّل" : n == 1008 ? "يحتاج رصيداً مدفوعاً" : "رفضت الشركة الطلب (\(n))") }
            return o
        }
        throw Fail("رد غير مفهوم")
    }

    static func models(_ f: Friend) async throws -> [String] {
        let spare = ["exaone": ["k-exaone_v2.5"], "minimax": ["MiniMax-M3"], "zai": ["glm-4.7-flash", "glm-5.3-flash"], "upstage": ["solar-pro3", "solar-pro2"], "hunyuan": ["hunyuan-turbos-latest"]][f.id]
        let o: [String: Any]
        do { o = try await call(f, "/models", nil) } catch { if let spare, error.localizedDescription.hasPrefix("رد غير") || error.localizedDescription.hasPrefix("النموذج") { return spare }; throw error }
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
        case "claude": want = ["haiku", "sonnet"]
        case "xai": want = ["grok.*fast", "^grok"]
        case "zai": want = ["^glm-4.7-flash$", "^glm-[0-9.]+-flash$", "^glm.*flash", "^glm"]
        case "qwen": want = ["^qwen[0-9.]+-plus$", "^qwen[0-9.]+-flash$", "^qwen-plus", "^qwen"]
        case "deepseek": want = ["flash", "chat", "deepseek"]
        case "kimi": want = ["^kimi-k[0-9.]+$", "^kimi", "moonshot"]
        case "minimax": want = ["^MiniMax-M[0-9.]+$", "^MiniMax"]
        case "stepfun": want = ["^step-.*flash", "^step-"]
        case "seed": want = ["seed.*(lite|flash|mini|turbo)", "seed"]
        case "hunyuan": want = ["turbos-latest", "^hy", "hunyuan"]
        case "ernie": want = ["^ernie-.*turbo", "^ernie"]
        case "silicon": want = ["(?i)qwen3", "(?i)glm", "(?i)deepseek"]
        case "exaone": want = ["(?i)^k-exaone", "(?i)exaone"]
        case "upstage": want = ["^solar-pro[0-9]*$", "^solar"]
        case "mistral": want = ["mistral-medium-latest", "mistral-small-latest", "mistral-large-latest"]
        default: want = ["latest", "chat", "instruct"]
        }
        for w in want {
            let hit = l.filter { $0.range(of: w, options: .regularExpression) != nil }.sorted { $0.compare($1, options: .numeric) == .orderedDescending }
            if let h = hit.first { return h }
        }
        return f.id == "openrouter" ? "openrouter/free" : l.first
    }

    /// الأقوى عند الشركة. المجاني يبقى على نموذجه المجاني حتى لا يُخصم منه
    static func strongest(_ f: Friend, _ all: [String]) -> String {
        let want: [String]
        switch f.id {
        case "openai": want = ["^gpt-[0-9.]+$"]
        case "claude": want = ["opus", "sonnet"]
        case "xai": want = ["^grok-[0-9.]+$"]
        case "qwen": want = ["^qwen[0-9.]+-max$", "^qwen-max$"]
        case "deepseek": want = ["pro$", "reasoner"]
        case "mistral": want = ["mistral-large-latest"]
        case "seed": want = ["seed.*pro"]
        default: want = []
        }
        for w in want { if let h = all.filter({ $0.range(of: w, options: .regularExpression) != nil }).sorted(by: { $0.compare($1, options: .numeric) == .orderedDescending }).first { return h } }
        return f.model
    }
    /// ترتيب من يُسأل أولاً في «اسأل الأقوى» إذا لم يختر صاحبه
    static var ranked: [Friend] {
        let o = ["claude", "openai", "gemini", "xai", "deepseek", "qwen", "kimi", "zai", "minimax", "seed", "mistral", "openrouter", "groq", "venice", "silicon", "stepfun", "hunyuan", "ernie", "exaone", "upstage"]
        return active.sorted { (o.firstIndex(of: $0.id) ?? 50) < (o.firstIndex(of: $1.id) ?? 50) }
    }
    /// جواب كامل من ذكاء كبير. turns: رسائل هذه المحادثة وحدها
    static func deep(_ f: Friend, _ turns: [(Bool, String)]) async throws -> String {
        let sys = "أنت خبير يجيب بالعربية الفصيحة الواضحة. ابدأ بالجواب، ثم ما يلزم من التفصيل. فرّق بين المؤكد والمرجح، واذكر تاريخ المعلومة التي تتغير، ولا تخترع مصدراً ولا رقماً. لا تجامل. اليوم \(Talk.today())."
        let msgs = [["role": "system", "content": sys]] + turns.map { ["role": $0.0 ? "user" : "assistant", "content": $0.1] }
        func go(_ m: String) async throws -> String { try text(await call(f, "/chat/completions", ["model": m, "messages": msgs], slow: true)) }
        let top = f.best ?? f.model
        do { return try await go(top) } catch { if top == f.model { throw error }; return try await go(f.model) } // الأقوى غير متاح لحسابه
    }
    /// يجرب بالترتيب حتى يجيب واحد
    static func strong(_ turns: [(Bool, String)], first: String?, step: @escaping @Sendable (String) -> Void) async throws -> (Friend, String, String) {
        var l = ranked; if let i = l.firstIndex(where: { $0.id == first }) { l.insert(l.remove(at: i), at: 0) }
        if l.isEmpty { throw Fail("اربط ذكاءً واحداً على الأقل من تبويب العقل") }
        var log = ""
        for f in l.prefix(3) {
            try Task.checkCancellation(); step(f.name)
            do { return (f, try await deep(f, turns), log) } catch { if Task.isCancelled { throw error }; log += "\(f.name): \(error.localizedDescription)\n" }
        }
        throw Fail("لم يجب أحد:\n" + log.trimmingCharacters(in: .newlines))
    }
    private static func text(_ o: [String: Any]) throws -> String {
        let m = ((o["choices"] as? [[String: Any]])?.first?["message"] as? [String: Any])?["content"] as? String ?? ""
        let t = m.replacingOccurrences(of: "(?s)<think>.*?</think>", with: "", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { throw Fail("رد فارغ") }
        return Arabic.digits(t)
    }

    static func ask(_ f: Friend, _ q: String) async throws -> String {
        let sys = "أجب بالعربية باختصار ودقة، في أقل من 150 كلمة. ابدأ بالجواب. اذكر التاريخ الذي تعود إليه معلومتك إذا كانت مما يتغير. إذا لم تكن متأكداً فقل ذلك ولا تخترع."
        return try text(await call(f, "/chat/completions", ["model": f.model, "messages": [["role": "system", "content": sys], ["role": "user", "content": q]]]))
    }
    /// يسأل حتى أربعة معاً، ومن يتعطل لا يعطل غيره
    static func consult(_ q: String) async -> (views: [(Friend, String)], log: String) {
        let l = Array(ranked.prefix(4)); if l.isEmpty { return ([], "") }
        return await withTaskGroup(of: (Int, String?, String).self) { g in
            for (i, f) in l.enumerated() { g.addTask { do { return (i, try await ask(f, q), "") } catch { return (i, nil, error.localizedDescription) } } }
            var v: [(Int, String)] = [], log = ""
            for await (i, t, e) in g { if let t { v.append((i, t)); log += "\(l[i].name): \(t.count)\n" } else { log += "\(l[i].name): \(e)\n" } }
            return (v.sorted { $0.0 < $1.0 }.map { (l[$0.0], $0.1) }, log)
        }
    }
}
