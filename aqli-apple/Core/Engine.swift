import Foundation
import llama

struct Fail: LocalizedError { let why: String; init(_ w: String) { why = w }; var errorDescription: String? { why } }

final class Flag: @unchecked Sendable {
    private let l = NSLock(); private var v = false
    var on: Bool { get { l.lock(); defer { l.unlock() }; return v } set { l.lock(); v = newValue; l.unlock() } }
}

/// تشغيل النموذج داخل الجهاز. كل العمل على طابور واحد
final class Engine: @unchecked Sendable {
    struct Out { var raw: String; var full: Bool; var stopped: Bool; var tokens: Int; var speed: Double }

    let stop = Flag()
    private(set) var form: Form = .chatml
    private(set) var limit = 0
    private(set) var path: String?
    private let queue = DispatchQueue(label: "engine", qos: .userInitiated)
    private var model: OpaquePointer?, ctx: OpaquePointer?, vocab: OpaquePointer?
    private var past: [llama_token] = []
    private static let boot: Void = { llama_backend_init() }()
    private static let logLock = NSLock()
    nonisolated(unsafe) private static var lastLog: [String] = []
    /// آخر رسائل الخطأ من المحرك لسجل التشخيص
    static var errors: String { logLock.lock(); defer { logLock.unlock() }; return lastLog.joined() }

    private func run<T>(_ f: @escaping () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { c in queue.async { c.resume(with: Result(catching: f)) } }
    }

    func load(_ file: String, context: Int, gpu: Bool) async throws {
        try await run { [self] in
            _ = Engine.boot
            llama_log_set({ level, text, _ in
                guard level == GGML_LOG_LEVEL_ERROR || level == GGML_LOG_LEVEL_WARN, let text else { return }
                Engine.logLock.lock(); Engine.lastLog.append(String(cString: text)); if Engine.lastLog.count > 40 { Engine.lastLog.removeFirst() }; Engine.logLock.unlock()
            }, nil)
            free()
            var mp = llama_model_default_params(); mp.n_gpu_layers = gpu ? 999 : 0
            guard let m = llama_model_load_from_file(file, mp) else { throw Fail("الملف لا يعمل أو غير مكتمل") }
            model = m; vocab = llama_model_get_vocab(m)
            form = Form.of(llama_model_chat_template(m, nullptr()).map { String(cString: $0) } ?? "")
            limit = min(context, Int(llama_model_n_ctx_train(m)))
            do { try open(gpu) } catch { free(); throw error }
            path = file
        }
    }
    private func nullptr() -> UnsafePointer<CChar>? { nil }

    private func open(_ gpu: Bool) throws {
        if let c = ctx { llama_free(c); ctx = nil }
        past = []
        var cp = llama_context_default_params()
        cp.n_ctx = UInt32(limit); cp.n_batch = 512; cp.n_ubatch = 512; cp.n_seq_max = 1
        let t = Int32(max(2, min(gpu ? 4 : 8, ProcessInfo.processInfo.activeProcessorCount - (gpu ? 2 : 0))))
        cp.n_threads = t; cp.n_threads_batch = t
        cp.offload_kqv = gpu; cp.op_offload = gpu
        guard let c = llama_init_from_model(model, cp) else { throw Fail("الذاكرة المتاحة لا تكفي هذا العقل") }
        ctx = c; onGPU = gpu
    }
    private var onGPU = true

    private func free() {
        if let c = ctx { llama_free(c) }; if let m = model { llama_model_free(m) }
        ctx = nil; model = nil; vocab = nil; past = []; path = nil
    }
    func unload() async { _ = try? await run { self.free() } }

    private func tokens(_ p: [Piece]) -> [llama_token] {
        var out: [llama_token] = []
        if let v = vocab, llama_vocab_get_add_bos(v) { out.append(llama_vocab_bos(v)) }
        for x in p where !x.text.isEmpty {
            let n = Int32(x.text.utf8.count)
            var b = [llama_token](repeating: 0, count: Int(n) + 8)
            var k = llama_tokenize(vocab, x.text, n, &b, Int32(b.count), false, x.special)
            if k < 0 { b = [llama_token](repeating: 0, count: Int(-k)); k = llama_tokenize(vocab, x.text, n, &b, Int32(b.count), false, x.special) }
            out += b.prefix(Int(max(0, k)))
        }
        return out
    }
    func count(_ p: [Piece]) async -> Int { (try? await run { self.tokens(p).count }) ?? 0 }

    /// يبني الطلب من المحادثة ويسقط الأقدم إذا زاد عن السعة، ثم يولد الجواب
    func say(_ pieces: [Piece], max cap: Int, warmth: Double, fresh: Bool = true, each: @escaping @Sendable (String) -> Void) async throws -> Out {
        if fresh { stop.on = false }
        return try await run { [self] in
            guard let ctx, let vocab else { throw Fail("العقل غير محمّل") }
            let want = tokens(pieces)
            guard want.count < limit - 16 else { throw Fail("النص أطول من سعة العقل") }
            try reuse(want)
            var i = past.count
            while i < want.count {
                if stop.on { return Out(raw: "", full: false, stopped: true, tokens: 0, speed: 0) }
                let part = Array(want[i..<min(i + 512, want.count)])
                try feed(part); i += part.count
            }
            let chain = llama_sampler_chain_init(llama_sampler_chain_default_params())
            defer { llama_sampler_free(chain) }
            if warmth <= 0 { llama_sampler_chain_add(chain, llama_sampler_init_greedy()) } else {
                llama_sampler_chain_add(chain, llama_sampler_init_top_k(64))
                llama_sampler_chain_add(chain, llama_sampler_init_top_p(0.95, 1))
                llama_sampler_chain_add(chain, llama_sampler_init_min_p(0.03, 1))
                llama_sampler_chain_add(chain, llama_sampler_init_temp(Float(warmth)))
                llama_sampler_chain_add(chain, llama_sampler_init_dist(UInt32.random(in: 1...UInt32.max - 1)))
            }
            var bytes: [UInt8] = [], text = "", made = 0, last = Date.distantPast
            let t0 = Date()
            var full = false, halted = false
            while true {
                if stop.on { halted = true; break }
                if made >= cap || past.count >= limit - 2 { full = true; break }
                let t = llama_sampler_sample(chain, ctx, -1)
                if llama_vocab_is_eog(vocab, t) { break }
                var b = [CChar](repeating: 0, count: 256)
                let n = llama_token_to_piece(vocab, t, &b, 256, 0, true)
                if n > 0 { bytes += b.prefix(Int(n)).map { UInt8(bitPattern: $0) } }
                // حرف عربي قد ينقسم على رمزين: لا نعرض إلا الحروف المكتملة
                if let s = String(validatingUTF8: bytes.map { CChar(bitPattern: $0) } + [0]) { text += s; bytes = [] }
                made += 1
                if Date().timeIntervalSince(last) > 0.07 { last = Date(); each(text) }
                if made % 64 == 0, Engine.looping(text) { full = true; break }
                try feed([t])
            }
            each(text)
            return Out(raw: text, full: full, stopped: halted, tokens: made, speed: Double(made) / max(0.01, Date().timeIntervalSince(t0)))
        }
    }

    /// حلقة تكرار: آخر مقطع معاد 4 مرات
    static func looping(_ s: String) -> Bool {
        let u = Array(s.utf16.suffix(800))
        for n in [12, 20, 32, 48, 64, 96, 140] where u.count >= n * 4 {
            let a = u.suffix(n)
            if (1...3).allSatisfy({ u.dropLast(n * $0).suffix(n).elementsEqual(a) }), Set(a).count > 3 { return true }
        }
        return false
    }

    private func feed(_ t: [llama_token]) throws {
        var t = t; let n = Int32(t.count)
        let r = t.withUnsafeMutableBufferPointer { llama_decode(ctx, llama_batch_get_one($0.baseAddress, n)) }
        if r != 0 { try? open(onGPU); throw Fail("توقف المحرك (\(r))") }
        past += t
    }

    /// يبقي الجزء المشترك من المحادثة في ذاكرة النموذج بدل قراءته من جديد
    private func reuse(_ want: [llama_token]) throws {
        var k = 0
        while k < past.count, k < want.count - 1, past[k] == want[k] { k += 1 }
        if k == past.count { return }
        let mem = llama_get_memory(ctx), window = Int(llama_model_n_swa(model))
        let low = Int(llama_memory_seq_pos_min(mem, 0))
        let fits = k > 0 && (window == 0 || low <= Swift.max(0, k - window))
        if fits, llama_memory_seq_rm(mem, 0, llama_pos(k), -1) { past = Array(past.prefix(k)); return }
        llama_memory_clear(mem, true); past = []
    }
}
