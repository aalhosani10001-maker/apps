import SwiftUI

struct BrainInfo: Identifiable { var id: String { file }; let file: String, name: String, about: String, size: Double, url: String }

/// تنزيل العقول في الخلفية مع إكمال بعد الانقطاع
final class Downloads: NSObject, ObservableObject, URLSessionDownloadDelegate, @unchecked Sendable {
    static let shared = Downloads()
    static let list = [
        BrainInfo(file: "gemma-4-E4B-it-qat-UD-Q4_K_XL.gguf", name: "العقل الكبير", about: "الأذكى والأفضل بالعربي. مناسب لجهازك.", size: 4.2, url: "https://huggingface.co/unsloth/gemma-4-E4B-it-qat-GGUF/resolve/main/gemma-4-E4B-it-qat-UD-Q4_K_XL.gguf"),
        BrainInfo(file: "gemma-4-E2B-it-qat-UD-Q4_K_XL.gguf", name: "العقل السريع", about: "أخف على البطارية وأسرع، وأقل عمقاً.", size: 2.6, url: "https://huggingface.co/unsloth/gemma-4-E2B-it-qat-GGUF/resolve/main/gemma-4-E2B-it-qat-UD-Q4_K_XL.gguf"),
        BrainInfo(file: "Qwen3.5-4B-UD-Q4_K_XL.gguf", name: "العقل المحلل", about: "قوي في الحساب والمنطق والبرمجة.", size: 2.9, url: "https://huggingface.co/unsloth/Qwen3.5-4B-GGUF/resolve/main/Qwen3.5-4B-UD-Q4_K_XL.gguf")
    ]
    struct Going: Equatable { var got: Int64 = 0, all: Int64 = 0, paused = false, error: String? }
    @Published private(set) var going: [String: Going] = [:]
    @Published private(set) var files: [String] = []
    var finished: (() -> Void)?
    private let dir: URL
    private var tasks: [String: URLSessionDownloadTask] = [:]
    private lazy var session: URLSession = {
        let c = URLSessionConfiguration.background(withIdentifier: "com.abdelaziz.aqli.brains")
        c.isDiscretionary = false; c.sessionSendsLaunchEvents = true; c.timeoutIntervalForResource = 7 * 86400
        return URLSession(configuration: c, delegate: self, delegateQueue: .main)
    }()

    private override init() {
        dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Brains")
        super.init()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var d = dir; var v = URLResourceValues(); v.isExcludedFromBackup = true; try? d.setResourceValues(v)
        scan()
        session.getAllTasks { all in DispatchQueue.main.async {
            for t in all.compactMap({ $0 as? URLSessionDownloadTask }) where t.state == .running || t.state == .suspended {
                guard let f = t.taskDescription else { continue }
                self.tasks[f] = t; self.going[f] = Going(got: t.countOfBytesReceived, all: t.countOfBytesExpectedToReceive)
            }
            for f in self.saved() where self.going[f] == nil && !self.has(f) { self.going[f] = Going(paused: true) }
        } }
    }
    func url(_ f: String) -> URL { dir.appendingPathComponent(f) }
    func has(_ f: String) -> Bool { FileManager.default.fileExists(atPath: url(f).path) }
    static func title(_ f: String) -> String { list.first { $0.file == f }?.name ?? (f as NSString).deletingPathExtension }
    private func scan() {
        let all = ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []).filter { $0.hasSuffix(".gguf") }
        files = Self.list.map(\.file).filter(all.contains) + all.filter { f in !Self.list.contains { $0.file == f } }.sorted()
    }
    private func hold(_ f: String) -> URL { dir.appendingPathComponent(f + ".resume") }
    private func saved() -> [String] { ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []).filter { $0.hasSuffix(".resume") }.map { String($0.dropLast(7)) } }
    private func link(_ f: String) -> URL? { (Self.list.first { $0.file == f }?.url ?? UserDefaults.standard.string(forKey: "link." + f)).flatMap(URL.init(string:)) }

    func start(_ f: String) {
        guard tasks[f] == nil, !has(f) else { return }
        let need = (Self.list.first { $0.file == f }?.size ?? 1) * 1e9 + 1.5e9
        if let free = try? dir.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage, Double(free) < need {
            going[f] = Going(error: "المساحة لا تكفي. فرّغ \(String(format: "%.1f", need / 1e9)) قيقا وجرب"); return
        }
        let t: URLSessionDownloadTask
        if let d = try? Data(contentsOf: hold(f)) { t = session.downloadTask(withResumeData: d); try? FileManager.default.removeItem(at: hold(f)) }
        else if let u = link(f) { t = session.downloadTask(with: u) } else { return }
        t.taskDescription = f; tasks[f] = t
        var g = going[f] ?? Going(); g.paused = false; g.error = nil; going[f] = g
        t.resume()
    }
    func pause(_ f: String) {
        guard let t = tasks[f] else { return }
        t.cancel { d in DispatchQueue.main.async { if let d { try? d.write(to: self.hold(f)) }; self.tasks[f] = nil; self.going[f]?.paused = true } }
    }
    func cancel(_ f: String) { tasks[f]?.cancel(); tasks[f] = nil; going[f] = nil; try? FileManager.default.removeItem(at: hold(f)) }
    func remove(_ f: String) { try? FileManager.default.removeItem(at: url(f)); scan() }

    /// عقل من رابط مباشر يضيفه المستخدم
    func custom(_ s: String) -> Bool {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "/blob/", with: "/resolve/")
        guard let u = URL(string: t), u.scheme == "https", u.pathExtension.lowercased() == "gguf" else { return false }
        UserDefaults.standard.set(t, forKey: "link." + u.lastPathComponent); start(u.lastPathComponent); return true
    }
    /// ملف عقل من الجهاز: ننقله إن كان نسخة مؤقتة
    func adopt(_ u: URL) {
        let to = url(u.lastPathComponent)
        DispatchQueue.global(qos: .userInitiated).async {
            try? FileManager.default.removeItem(at: to)
            do { do { try FileManager.default.moveItem(at: u, to: to) } catch { try FileManager.default.copyItem(at: u, to: to) }; DispatchQueue.main.async { self.done(u.lastPathComponent) } }
            catch { let e = error.localizedDescription; Task { @MainActor in AppModel.shared.toast = e } }
        }
    }
    private func done(_ f: String) {
        tasks[f] = nil; going[f] = nil; try? FileManager.default.removeItem(at: hold(f)); scan()
        Task { @MainActor in
            let a = AppModel.shared; a.toast = "«\(Self.title(f))» جاهز"
            if a.brain != .ready { a.use(f) }
        }
    }

    func urlSession(_ s: URLSession, downloadTask t: URLSessionDownloadTask, didWriteData: Int64, totalBytesWritten got: Int64, totalBytesExpectedToWrite all: Int64) {
        guard let f = t.taskDescription, tasks[f] != nil else { return }
        let g = going[f] ?? Going()
        if got - g.got > 4_000_000 || got == all || g.all != all { going[f] = Going(got: got, all: all) }
    }
    func urlSession(_ s: URLSession, downloadTask t: URLSessionDownloadTask, didFinishDownloadingTo at: URL) {
        guard let f = t.taskDescription else { return }
        let code = (t.response as? HTTPURLResponse)?.statusCode ?? 200
        let head = (try? FileHandle(forReadingFrom: at)).flatMap { h -> Data? in defer { try? h.close() }; return try? h.read(upToCount: 4) }
        guard code == 200 || code == 206, head == Data("GGUF".utf8) else { tasks[f] = nil; going[f] = Going(error: "الرابط لم يعطِ ملفاً صالحاً (\(code))"); return }
        try? FileManager.default.removeItem(at: url(f))
        do { try FileManager.default.moveItem(at: at, to: url(f)); done(f) } catch { tasks[f] = nil; going[f] = Going(error: error.localizedDescription) }
    }
    func urlSession(_ s: URLSession, task t: URLSessionTask, didCompleteWithError e: Error?) {
        guard let e = e as NSError?, let f = t.taskDescription, tasks[f] === t else { return }
        tasks[f] = nil
        if let d = e.userInfo[NSURLSessionDownloadTaskResumeData] as? Data { try? d.write(to: hold(f)) }
        guard e.code != NSURLErrorCancelled else { return }
        var g = going[f] ?? Going(); g.paused = true; g.error = "انقطع التنزيل. اضغط إكمال."; going[f] = g
        let why = "\(e.domain) \(e.code)"; Task { @MainActor in AppModel.shared.note("تنزيل \(f): \(why)") }
    }
    func urlSessionDidFinishEvents(forBackgroundURLSession s: URLSession) { finished?(); finished = nil }
}
