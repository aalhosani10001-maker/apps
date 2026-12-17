import Photos
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// طابور ضغط عدة فيديوهات واحداً بعد الآخر
@MainActor
final class CompressQueue: ObservableObject {
    enum Source { case photo(PhotosPickerItem), file(URL) }
    enum State: Equatable { case waiting, working(Double), done, kept, failed(String) }

    struct Job: Identifiable {
        let id = UUID()
        let source: Source
        var name: String
        var before: Int64 = 0
        var after: Int64 = 0
        var state: State = .waiting
        var assetID: String? {
            if case .photo(let p) = source { return p.itemIdentifier }
            return nil
        }
    }

    @Published var jobs: [Job] = []
    @Published var running = false
    @Published var level = CompressLevel.same
    @Published var deleteOriginals = false
    @Published var note: String?
    private var flag = VideoCompressor.Flag()
    private var task: Task<Void, Never>?

    var saved: Int64 { jobs.reduce(0) { $0 + ($1.state == .done ? $1.before - $1.after : 0) } }
    var totalBefore: Int64 { jobs.reduce(0) { $0 + $1.before } }
    var hasPhotoJobs: Bool { jobs.contains { $0.assetID != nil } }

    func add(photos: [PhotosPickerItem]) {
        for (i, p) in photos.enumerated() where !jobs.contains(where: { $0.assetID != nil && $0.assetID == p.itemIdentifier }) {
            jobs.append(Job(source: .photo(p), name: "فيديو \(jobs.count + i + 1)"))
        }
    }

    func add(files: [URL]) {
        for u in files { jobs.append(Job(source: .file(u), name: u.deletingPathExtension().lastPathComponent)) }
    }

    func clearFinished() { jobs.removeAll { $0.state != .waiting } ; note = nil }

    func start() {
        guard !running else { return }
        running = true
        note = nil
        flag = VideoCompressor.Flag()
        let f = flag
        Platform.keepAwake(true)
        task = Task {
            defer { running = false; Platform.keepAwake(false) }
            var toDelete: [String] = []
            for idx in jobs.indices where jobs[idx].state == .waiting {
                if f.cancelled { break }
                let job = jobs[idx]
                jobs[idx].state = .working(0)
                var temp: URL?
                var scoped = false
                do {
                    // 1) الملف المصدر
                    let src: URL
                    switch job.source {
                    case .photo(let item):
                        guard let pf = try await item.loadTransferable(type: PickedFile.self) else { throw err("تعذّر تحميل الفيديو من الصور") }
                        src = pf.url; temp = pf.url
                    case .file(let u):
                        scoped = u.startAccessingSecurityScopedResource()
                        src = u
                    }
                    jobs[idx].before = VideoCompressor.fileSize(src)
                    // 2) الضغط
                    let i = idx
                    let r = try await VideoCompressor.compress(src, level: level, flag: f) { p in
                        Task { @MainActor in if case .working = self.jobs[i].state { self.jobs[i].state = .working(p) } }
                    }
                    // 3) الحفظ
                    if let out = r.url {
                        switch job.source {
                        case .photo:
                            guard await Self.saveToPhotos(out, like: job.assetID) else { throw err("تعذّر الحفظ في الصور، اسمح للتطبيق بالوصول الكامل") }
                            if let id = job.assetID { toDelete.append(id) }
                        case .file(let u):
                            let dst = Self.siblingURL(for: u)
                            try? FileManager.default.removeItem(at: dst)
                            do { try FileManager.default.moveItem(at: out, to: dst) } catch {
                                // لا يمكن الكتابة بجانب الأصل: نحفظه في الصور
                                guard await Self.saveToPhotos(out, like: nil) else { throw error }
                            }
                        }
                        try? FileManager.default.removeItem(at: out)
                        jobs[idx].after = r.after
                        jobs[idx].state = .done
                    } else {
                        jobs[idx].after = r.before
                        jobs[idx].state = .kept
                    }
                } catch is CancellationError {
                    jobs[idx].state = .waiting
                } catch {
                    jobs[idx].state = .failed(error.localizedDescription)
                    Diag.shared.log("ضغط الفيديو: \(error)")
                }
                if scoped, case .file(let u) = job.source { u.stopAccessingSecurityScopedResource() }
                if let temp { try? FileManager.default.removeItem(at: temp) }
            }
            if deleteOriginals, !toDelete.isEmpty, !f.cancelled {
                if await Self.deleteAssets(toDelete) { note = "حُذفت النسخ الأصلية (تبقى 30 يوماً في «المحذوفة مؤخراً»)" }
            }
            Diag.shared.log("ضغط الفيديو: وفّر \(Self.mb(saved))")
        }
    }

    func cancel() { flag.cancelled = true }

    // MARK: الصور

    /// يحفظ النسخة المضغوطة بتاريخ الأصل وموقعه حتى تبقى في مكانها بين صورك
    static func saveToPhotos(_ url: URL, like assetID: String?) async -> Bool {
        let status = await PHPhotoLibrary.requestAuthorization(for: assetID == nil ? .addOnly : .readWrite)
        guard status == .authorized || status == .limited else { return false }
        let original = assetID.flatMap { PHAsset.fetchAssets(withLocalIdentifiers: [$0], options: nil).firstObject }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                let r = PHAssetCreationRequest.forAsset()
                let o = PHAssetResourceCreationOptions()
                o.shouldMoveFile = false
                r.addResource(with: .video, fileURL: url, options: o)
                if let a = original {
                    r.creationDate = a.creationDate
                    r.location = a.location
                    r.isFavorite = a.isFavorite
                }
            }
            return true
        } catch {
            Diag.shared.log("حفظ الفيديو المضغوط: \(error)")
            return false
        }
    }

    static func deleteAssets(_ ids: [String]) async -> Bool {
        let assets = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
        guard assets.count > 0 else { return false }
        do {
            try await PHPhotoLibrary.shared().performChanges { PHAssetChangeRequest.deleteAssets(assets) }
            return true
        } catch { return false }
    }

    static func siblingURL(for u: URL) -> URL {
        u.deletingLastPathComponent().appendingPathComponent(u.deletingPathExtension().lastPathComponent + "-مضغوط.mov")
    }

    static func mb(_ b: Int64) -> String {
        let m = Double(b) / 1_048_576
        return m >= 1024 ? String(format: "%.2f جيجابايت", m / 1024) : String(format: "%.0f ميجابايت", m)
    }

    private func err(_ m: String) -> NSError { NSError(domain: "laqta", code: 81, userInfo: [NSLocalizedDescriptionKey: m]) }
}

/// «ضغط الفيديو»: اختر فيديوهات كثيرة مرة واحدة، فتصغر بدون فرق ملحوظ في الجودة وترجع لصورك
struct CompressView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var q = CompressQueue()
    @State private var picks: [PhotosPickerItem] = []
    @State private var showFiles = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SheetHeader(title: "ضغط الفيديو") { q.cancel(); dismiss() }
            Text("اختر فيديو واحداً أو مجموعة، ويصغّر حجمها بترميز أكفأ مع نفس الدقة وعدد الإطارات والصوت. الفيديو المضغوط يُحفظ في صورك بنفس تاريخه ومكانه.")
                .font(.footnote).foregroundStyle(Theme.text2).fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                PhotosPicker(selection: $picks, maxSelectionCount: nil, selectionBehavior: .ordered, matching: .videos,
                             preferredItemEncoding: .current, photoLibrary: .shared()) {
                    Label("من الصور", systemImage: "photo.on.rectangle").frame(maxWidth: .infinity).padding(.vertical, 10)
                        .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                Button { showFiles = true } label: {
                    Label("من الملفات", systemImage: "folder").frame(maxWidth: .infinity).padding(.vertical, 10)
                        .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            }
            .disabled(q.running)
            #if os(iOS)
            Text("في الملفات: المس الفيديوهات لتحديدها، ثم اضغط زر الفتح بالأعلى.")
                .font(.caption).foregroundStyle(Theme.text2)
            #endif

            Picker("المستوى", selection: $q.level) {
                ForEach(CompressLevel.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden().disabled(q.running)

            if q.hasPhotoJobs {
                Toggle("احذف الأصل بعد حفظ النسخة المضغوطة", isOn: $q.deleteOriginals)
                    .font(.subheadline).tint(Theme.accent).disabled(q.running)
                if q.deleteOriginals {
                    Text("هذا اللي يفضّي مساحة جوالك. الأصل يروح «المحذوفة مؤخراً» ويبقى 30 يوماً، وجوالك يطلب تأكيدك.")
                        .font(.caption).foregroundStyle(Theme.text2)
                }
            }

            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(q.jobs) { row($0) }
                }
            }

            if q.saved > 0 {
                Text("وفّرت \(CompressQueue.mb(q.saved))").font(.headline).foregroundStyle(Theme.accent)
            }
            if let n = q.note { Text(n).font(.caption).foregroundStyle(Theme.text2) }

            HStack(spacing: 10) {
                if q.running {
                    Button(role: .cancel) { q.cancel() } label: { Text("إيقاف").frame(maxWidth: .infinity).padding(.vertical, 8) }
                        .buttonStyle(.bordered)
                } else {
                    Button { q.start() } label: {
                        Label("ابدأ الضغط", systemImage: "arrow.down.right.and.arrow.up.left").bold()
                            .frame(maxWidth: .infinity).padding(.vertical, 8)
                    }
                    .buttonStyle(.borderedProminent).tint(Theme.accent).foregroundStyle(.black)
                    .disabled(!q.jobs.contains { $0.state == .waiting })
                    if q.jobs.contains(where: { $0.state != .waiting }) {
                        Button("مسح المنتهية") { q.clearFinished() }.buttonStyle(.bordered)
                    }
                }
            }
        }
        .padding(20)
        .rtl()
        .onChange(of: picks) { items in
            q.add(photos: items)
            picks = []
        }
        .fileImporter(isPresented: $showFiles, allowedContentTypes: [.movie, .video, .audiovisualContent, .mpeg4Movie, .quickTimeMovie],
                      allowsMultipleSelection: true) { r in
            if case .success(let urls) = r { q.add(files: urls) }
        }
        .onDisappear { q.cancel() }
        .task {
            let a = ProcessInfo.processInfo.arguments
            if let i = a.firstIndex(of: "-demoCompressFile"), i + 1 < a.count {
                q.add(files: [URL(fileURLWithPath: a[i + 1])])
                if a.contains("-demoCompressRun") { q.start() }
            }
        }
    }

    private func row(_ j: CompressQueue.Job) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon(j.state)).foregroundStyle(color(j.state)).frame(width: 22)
            VStack(alignment: .leading, spacing: 3) {
                Text(j.name).font(.subheadline).lineLimit(1)
                Text(detail(j)).font(.caption).foregroundStyle(Theme.text2).lineLimit(2)
                if case .working(let p) = j.state { ProgressView(value: p).tint(Theme.accent) }
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 10))
    }

    private func detail(_ j: CompressQueue.Job) -> String {
        switch j.state {
        case .waiting: return j.before > 0 ? CompressQueue.mb(j.before) : "بالانتظار"
        case .working(let p): return "يضغط… \(Int(p * 100))%"
        case .done:
            let pct = j.before > 0 ? Int((1 - Double(j.after) / Double(j.before)) * 100) : 0
            return "\(CompressQueue.mb(j.before)) ← \(CompressQueue.mb(j.after)) (أصغر \(pct)%)"
        case .kept: return "حجمه مناسب أصلاً، تُرك كما هو (\(CompressQueue.mb(j.before)))"
        case .failed(let e): return e
        }
    }

    private func icon(_ s: CompressQueue.State) -> String {
        switch s {
        case .waiting: return "clock"
        case .working: return "gearshape.2"
        case .done: return "checkmark.circle.fill"
        case .kept: return "equal.circle"
        case .failed: return "exclamationmark.triangle.fill"
        }
    }

    private func color(_ s: CompressQueue.State) -> Color {
        switch s {
        case .done: return Theme.accent
        case .failed: return .red
        default: return Theme.text2
        }
    }
}
