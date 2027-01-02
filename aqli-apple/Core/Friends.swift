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
    /// نماذج بديلة إذا وصل الأول لحده
    var spare: [String]? = nil

    /// يعمل بلا مفتاح ولا حساب (الخدمة تسمح رسمياً بطلبين في الدقيقة لكل نموذج)
    var open: Bool { id.hasPrefix("free.") }
    var ready: Bool { open || !key.isEmpty }

    static let groups = ["أمريكية", "صينية", "كورية", "أوروبية", "أضفتها أنت"]
    static let known: [Friend] = [
        Friend(id: "free.gpt", name: "شات جي بي تي المفتوح", base: "https://oai.endpoints.kepler.ai.cloud.ovh.net/v1", page: "", free: true, about: "النموذج المفتوح من الشركة نفسها.", model: "gpt-oss-120b", group: "جاهزة", spare: ["gpt-oss-20b", "Mistral-Small-3.2-24B-Instruct-2506"]),
        Friend(id: "free.qwen", name: "كوين الكبير", base: "https://oai.endpoints.kepler.ai.cloud.ovh.net/v1", page: "", free: true, about: "صيني كبير، قوي في الشرح والتحليل.", model: "Qwen3.5-397B-A17B", group: "جاهزة", spare: ["Qwen3.8-27B", "Qwen3.6-27B"]),
        Friend(id: "free.deepseek", name: "ديب سيك السريع", base: "https://oai.endpoints.kepler.ai.cloud.ovh.net/v1", page: "", free: true, about: "صيني سريع ودقيق.", model: "DeepSeek-V4.1-Flash-1017", group: "جاهزة", spare: ["Meta-Llama-3_3-70B-Instruct", "gemma-4-26b-a4b"]),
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

/// سبب رفض الشركة. الرمز وحده لا يكفي: أكثرها يرسل 429 للحد وللرصيد وللزحام معاً
struct Reject: LocalizedError, Equatable {
    enum Why { case key, balance, limit, busy, model, region, closed, privacy, other }
    var why: Why, raw = ""
    var errorDescription: String? {
        switch why {
        case .key: "المفتاح غير صحيح. انسخه كاملاً من جديد من صفحة الشركة"
        case .balance: "المفتاح سليم، لكن الشركة تطلب رصيداً مدفوعاً في حسابك"
        case .limit: "وصلت للحد المجاني عند الشركة، جرب لاحقاً"
        case .busy: "خوادم الشركة مزدحمة الآن، جرب بعد قليل"
        case .model: "النموذج غير متاح لهذا الحساب"
        case .region: "الشركة لا تخدم بلدك حالياً"
        case .closed: "حسابك غير مفعّل لهذه الخدمة. أكمل التفعيل في صفحة الشركة"
        case .privacy: "اسمح بالنماذج المجانية من إعدادات الخصوصية في صفحة الشركة، ثم جرب"
        case .other: "رفضت الشركة الطلب"
        }
    }
    static func read(_ code: Int, _ body: String) -> Reject {
        let b = body.lowercased(), raw = "\(code) " + String(body.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).prefix(400))
        func has(_ l: [String]) -> Bool { l.contains(where: b.contains) }
        func r(_ w: Why) -> Reject { Reject(why: w, raw: raw) }
        if code == 401 { return r(.key) }
        if has(["unsupported_country", "not available in your country", "location is not supported", "unsupported region", "region is not supported", "country, region"]) { return r(.region) }
        if has(["data policy", "guardrail restrictions"]) { return r(.privacy) }
        // حصة النموذج المجانية صفر أو انتهت: غيره قد يعمل
        if has(["limit: 0", "freetieronly", "free tier of the model"]) { return r(.model) }
        if code == 402 || has(["insufficient balance", "insufficient_balance", "insufficient_quota", "insufficient credit", "insufficient_user_quota", "no resource package", "exceeded_current_quota", "recharge", "top up", "arrearage", "overdue", "credit balance", "any credits", "purchase credits", "add credits", "balance is insufficient", "not enough balance", "payment required", "1113"]) { return r(.balance) }
        if code >= 500 || has(["overload", "temporarily", "capacity", "service_tier_capacity"]) { return r(.busy) }
        if code == 429 { return r(.limit) }
        if [400, 403, 404, 422].contains(code), has(["api key", "api_key", "apikey", "invalid_iam_token", "authentication"]) { return r(.key) }
        if [400, 403, 404, 422].contains(code), has(["model", "endpoint"]) { return r(.model) }
        return r(code == 403 ? .closed : .other)
    }
}

/// يوقف الاتصال إذا ضغط «أوقف»
private final class Hold: @unchecked Sendable {
    private let l = NSLock(); private var t: URLSessionTask?, off = false
    func set(_ x: URLSessionTask) { l.lock(); t = x; let o = off; l.unlock(); if o { x.cancel() } }
    func stop() { l.lock(); off = true; let x = t; l.unlock(); x?.cancel() }
}

enum Friends {
    nonisolated(unsafe) static var list: [Friend] = []
    static var active: [Friend] { list.filter { $0.on && $0.ready && !$0.model.isEmpty } }
    private static let session: URLSession = { let c = URLSessionConfiguration.ephemeral; c.timeoutIntervalForRequest = 35; c.timeoutIntervalForResource = 45; return URLSession(configuration: c) }()
    /// النماذج الكبيرة تفكر قبل أن ترد
    private static let patient: URLSession = { let c = URLSessionConfiguration.ephemeral; c.timeoutIntervalForRequest = 180; c.timeoutIntervalForResource = 200; return URLSession(configuration: c) }()

    private static func call(_ f: Friend, _ path: String, _ body: [String: Any]?, slow: Bool = false) async throws -> [String: Any] {
        let b = f.base.trimmingCharacters(in: CharacterSet(charactersIn: " /\n"))
        guard let u = URL(string: b + path), u.scheme == "https" else { throw Fail("العنوان يجب أن يبدأ باتصال آمن") }
        var r = URLRequest(url: u); if !f.key.isEmpty { r.setValue("Bearer " + f.key, forHTTPHeaderField: "Authorization") }; r.setValue("application/json", forHTTPHeaderField: "Accept")
        if f.id == "claude" { r.setValue(f.key, forHTTPHeaderField: "x-api-key"); r.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version") }
        if let body { r.httpMethod = "POST"; r.setValue("application/json", forHTTPHeaderField: "Content-Type"); r.httpBody = try JSONSerialization.data(withJSONObject: body) }
        let q = r
        let hold = Hold()
        if let fake { let (d, c) = fake(q); return try read(f, d, c) }
        let (d, code): (Data, Int) = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { c in
                let t = (slow ? patient : session).dataTask(with: q) { d, r, e in if let d, let h = r as? HTTPURLResponse { c.resume(returning: (d, h.statusCode)) } else { c.resume(throwing: (e as? URLError)?.code == .timedOut ? Fail("تأخر في الرد") : e ?? Fail("لا رد")) } }
                hold.set(t); t.resume()
            }
        } onCancel: { hold.stop() }
        return try read(f, d, code)
    }
    /// للفحص فقط: رد مصطنع بدل الشبكة
    nonisolated(unsafe) static var fake: ((URLRequest) -> (Data, Int))?
    private static func read(_ f: Friend, _ d: Data, _ code: Int) throws -> [String: Any] {
        if code != 200 { throw Reject.read(code, String(decoding: d, as: UTF8.self).replacingOccurrences(of: f.key.isEmpty ? "\u{0}" : f.key, with: "***")) }
        if let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
            // بعض الشركات ترد بنجاح وفي داخله رفض
            if let b = o["base_resp"] as? [String: Any], let n = b["status_code"] as? Int, n != 0 {
                throw Reject(why: [1004, 2049].contains(n) ? .key : n == 1008 ? .balance : [1002, 1039, 1041, 2056].contains(n) ? .limit : .other, raw: "\(n) \(b["status_msg"] as? String ?? "")")
            }
            if o["choices"] == nil, o["data"] == nil, let e = o["error"] { throw Reject.read(400, "\(e)") }
            return o
        }
        throw Fail("رد غير مفهوم")
    }

    static func models(_ f: Friend) async throws -> [String] {
        let o: [String: Any]
        do { o = try await call(f, "/models", nil) } catch { // بعض الشركات بلا قائمة
            if let r = error as? Reject, r.why == .key { throw r }
            if let l = sure[f.id] { return l }; throw error
        }
        let l = ((o["data"] as? [[String: Any]]) ?? []).compactMap { $0["id"] as? String }.map { $0.hasPrefix("models/") ? String($0.dropFirst(7)) : $0 }
        // المجاني قد لا يظهر في القائمة
        return (sure[f.id] ?? []).filter { !l.contains($0) } + l
    }
    /// نماذج معروفة بالاسم عند الشركة، المجاني أولاً
    private static let sure = ["zai": ["glm-4.7-flash", "glm-4.5-flash"], "exaone": ["k-exaone_v2.5"], "minimax": ["MiniMax-M3"], "upstage": ["solar-pro3", "solar-pro2"], "hunyuan": ["hunyuan-turbos-latest"], "openrouter": ["openrouter/free"]]

    /// الأنسب للأسئلة العامة من قائمة الشركة نفسها، فلا يتعطل إذا تغيرت الأسماء
    static func pick(_ f: Friend, _ all: [String]) -> String? { choices(f, all).first }
    /// كل المناسب مرتباً، الأفضل أولاً
    static func choices(_ f: Friend, _ all: [String]) -> [String] {
        let skip = ["embed", "image", "tts", "audio", "whisper", "guard", "live", "vision", "video", "moderation", "transcribe", "realtime", "ocr", "rerank", "uncensored", "coder", "code", "robot", "computer", "search", "instruct-0", "veo", "imagen", "aqa", "dall", "sora", "safeguard", "content-safety", "lyria", "omni"]
        var l = all.filter { m in !skip.contains { m.lowercased().contains($0) } }
        if f.id == "openrouter" { l = l.filter { $0.hasSuffix(":free") || $0 == "openrouter/free" } }
        let want: [String]
        switch f.id {
        case "gemini": want = ["^gemini-[0-9.]+-flash$", "^gemini-.*flash", "^gemini"]
        case "groq": want = ["gpt-oss-120b", "qwen", "llama-3.3", "gpt-oss"]
        case "openrouter": want = ["gpt-oss-120b", "deepseek", "qwen", "^openrouter/free$", "gemma", "llama", "nemotron"]
        case "venice": want = ["glm", "qwen", "deepseek", "llama"]
        case "openai": want = ["^gpt-[0-9.]+-mini$", "^gpt-.*mini", "^gpt-"]
        case "claude": want = ["haiku", "sonnet"]
        case "xai": want = ["grok.*fast", "^grok"]
        case "zai": want = ["^glm-4.7-flash$", "^glm-4.5-flash$", "^glm-[0-9.]+-flash$", "^glm.*flash", "^glm"]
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
        var out: [String] = []
        for w in want {
            let hit = l.filter { $0.range(of: w, options: .regularExpression) != nil }.sorted { $0.compare($1, options: .numeric) == .orderedDescending }
            for h in hit where !out.contains(h) { out.append(h) }
        }
        return out.isEmpty ? Array(l.prefix(5)) : out
    }

    /// يربط بأول نموذج يجيب فعلاً، بدل أن يقف عند أول رفض
    static func link(_ x: Friend, step: @escaping @Sendable (Int) -> Void) async throws -> (friend: Friend, models: [String], waiting: Reject?) {
        var f = x; let all = try await models(f)
        var l = choices(f, all); if !f.model.isEmpty, all.contains(f.model) { l.removeAll { $0 == f.model }; l.insert(f.model, at: 0) }
        // واحد من كل عائلة أولاً، فلا تضيع المحاولات على نسخ النموذج نفسه
        let tries = Array(l.prefix(6)); guard !tries.isEmpty else { throw Fail("لا توجد نماذج متاحة لهذا المفتاح") }
        var seen: [(String, Reject)] = [], raw = ""
        for (i, m) in tries.enumerated() {
            try Task.checkCancellation(); step(i + 1); f.model = m
            do {
                _ = try await one(f, m, "ما عاصمة الإمارات؟")
                f.best = strongest(f, all); f.spare = Array(tries.filter { $0 != m }.prefix(3)); f.on = true
                return (f, [m] + all.filter { $0 != m }, nil)
            } catch let r as Reject {
                seen.append((m, r)); raw += "\(m): \(r.raw)\n"
                if [.key, .region, .closed, .privacy].contains(r.why) || r.why == .balance && !f.free && f.id != "qwen" { break }
            } catch { if (error as? URLError) != nil { throw error }; raw += "\(m): \(error.localizedDescription)\n"; seen.append((m, Reject(why: .other))) }
        }
        for w in [Reject.Why.key, .region, .closed, .privacy] { if let r = seen.first(where: { $0.1.why == w }) { throw Reject(why: w, raw: r.1.raw) } }
        // مؤقت: المفتاح سليم، فيُحفظ ويعمل عندما تفتح الشركة
        if let t = seen.first(where: { [.limit, .busy].contains($0.1.why) }) {
            f.model = t.0; f.best = strongest(f, all); f.spare = Array(tries.filter { $0 != t.0 }.prefix(3)); f.on = true
            return (f, [t.0] + all.filter { $0 != t.0 }, Reject(why: t.1.why, raw: raw))
        }
        throw Reject(why: seen.contains { $0.1.why == .balance } ? .balance : seen.last?.1.why ?? .other, raw: raw)
    }
    /// يعيد بنموذج بديل إذا كان الرفض يخص النموذج لا الحساب
    private static func relay(_ f: Friend, _ first: [String], _ go: (String) async throws -> String) async throws -> String {
        var l: [String] = []; for m in first + [f.model] + (f.spare ?? []) where !l.contains(m) { l.append(m) }
        var last: Error = Fail("لا رد")
        for m in l.prefix(4) {
            do { return try await go(m) } catch { last = error; if let r = error as? Reject, [.limit, .busy, .model, .balance, .other].contains(r.why) { continue }; throw error }
        }
        throw last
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
        let o = ["claude", "openai", "gemini", "xai", "deepseek", "qwen", "kimi", "minimax", "seed", "free.qwen", "free.gpt", "free.deepseek", "zai", "mistral", "openrouter", "groq", "venice", "silicon", "stepfun", "hunyuan", "ernie", "exaone", "upstage"]
        return active.sorted { (o.firstIndex(of: $0.id) ?? 50) < (o.firstIndex(of: $1.id) ?? 50) }
    }
    /// جواب كامل من ذكاء كبير. turns: رسائل هذه المحادثة وحدها
    static func deep(_ f: Friend, _ turns: [(Bool, String)]) async throws -> String {
        let sys = "أنت خبير يجيب بالعربية الفصيحة الواضحة. ابدأ بالجواب، ثم ما يلزم من التفصيل. فرّق بين المؤكد والمرجح، واذكر تاريخ المعلومة التي تتغير، ولا تخترع مصدراً ولا رقماً. لا تجامل. اليوم \(Talk.today())."
        let msgs = [["role": "system", "content": sys]] + turns.map { ["role": $0.0 ? "user" : "assistant", "content": $0.1] }
        return try await relay(f, [f.best ?? f.model]) { try text(await call(f, "/chat/completions", ["model": $0, "messages": msgs], slow: true)) }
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

    static func ask(_ f: Friend, _ q: String, finds: Bool = false) async throws -> String { try await relay(f, []) { try await one(f, $0, q, finds) } }
    private static func one(_ f: Friend, _ m: String, _ q: String, _ finds: Bool = false) async throws -> String {
        let sys = finds ? "رشّح حتى 6 مواقع أو أدوات معروفة فعلاً تلبي الطلب. كل واحد في سطر: الاسم كما هو | رابط الصفحة الرئيسية الرسمية كاملاً | ماذا يفعل بالعربية في أقل من 12 كلمة | مجاني أو مدفوع أو جزئي. لا مقدمة ولا خاتمة. لا تكتب رابطاً لست متأكداً منه." : "أجب بالعربية باختصار ودقة، في أقل من 150 كلمة. ابدأ بالجواب. اذكر التاريخ الذي تعود إليه معلومتك إذا كانت مما يتغير. إذا لم تكن متأكداً فقل ذلك ولا تخترع."
        return try text(await call(f, "/chat/completions", ["model": m, "messages": [["role": "system", "content": sys], ["role": "user", "content": q]]]))
    }
    private struct Reply: Sendable { var text: String, fail: String }
    /// يسأل حتى أربعة معاً، ومن يتعطل لا يعطل غيره
    static func consult(_ q: String, finds: Bool = false) async -> (views: [(Friend, String)], log: String) {
        let l = Array(ranked.prefix(4)); if l.isEmpty { return ([], "") }
        // مهمة مستقلة لكل ذكاء، ثم تُجمع بترتيبها
        let jobs: [Task<Reply, Never>] = l.map { f in
            Task { do { return Reply(text: try await ask(f, q, finds: finds), fail: "") } catch { return Reply(text: "", fail: error.localizedDescription) } }
        }
        var views: [(Friend, String)] = [], log = ""
        for (f, j) in zip(l, jobs) {
            let r = await withTaskCancellationHandler { await j.value } onCancel: { j.cancel() }
            if r.fail.isEmpty { views.append((f, r.text)); log += "\(f.name): \(r.text.count)\n" } else { log += "\(f.name): \(r.fail)\n" }
        }
        return (views, log)
    }
}
