import PhotosUI
import SwiftUI
#if os(macOS)
import AppKit
#endif

/// طابور تقسيم الفيديوهات حسب الحجم
@MainActor
final class SplitQueue: ObservableObject {
    enum Source { case photo(PhotosPickerItem), file(URL, temp: Bool) }
    enum State: Equatable { case waiting, working(Double), done(Int), failed(String) }

    struct Job: Identifiable {
        let id = UUID()
        let source: Source
        var name: String
        var size: Int64 = 0
        var state: State = .waiting
        var where_: String?
        var folder: URL?
        var assetID: String? { if case .photo(let p) = source { return p.itemIdentifier }; return nil }
    }

    @Published var jobs: [Job] = []
    @Published var running = false
    @Published var mb: Double = 200
    @Published var toPhotos = !Platform.isMac
    private var flag = VideoSplitter.Flag()

    func add(photos: [PhotosPickerItem]) {
        for p in photos { jobs.append(Job(source: .photo(p), name: "فيديو \(jobs.count + 1)")) }
    }

    func add(files: [URL], temp: Bool = false) {
        for u in files {
            var j = Job(source: .file(u, temp: temp), name: u.deletingPathExtension().lastPathComponent)
            let ok = u.startAccessingSecurityScopedResource()
            j.size = VideoCompressor.fileSize(u)
            if ok { u.stopAccessingSecurityScopedResource() }
            jobs.append(j)
        }
    }

    func clearFinished() { jobs.removeAll { $0.state != .waiting } }
    func cancel() { flag.cancelled = true }

    /// عدد الأجزاء المتوقع
    func estimate(_ j: Job) -> Int? {
        guard j.size > 0, mb > 0 else { return nil }
        return max(1, Int(ceil(Double(j.size) / Double(VideoSplitter.bytes(forMB: mb)))))
    }

    /// مجلد الأجزاء داخل التطبيق (يظهر في تطبيق الملفات: على هذا الآيفون ← لقطة ← مقاطع مقسمة)
    static func appFolder(_ name: String) -> URL {
        #if os(macOS)
        let base = FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask)[0].appendingPathComponent("لقطة - مقاطع مقسمة")
        #else
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("مقاطع مقسمة")
        #endif
        return base.appendingPathComponent(name)
    }

    func start() {
        guard !running else { return }
        running = true
        flag = VideoSplitter.Flag()
        let f = flag
        let limit = VideoSplitter.bytes(forMB: mb)
        let photos = toPhotos
        Platform.keepAwake(true)
        Task {
            defer { running = false; Platform.keepAwake(false) }
            for idx in jobs.indices where jobs[idx].state == .waiting {
                if f.cancelled { break }
                let job = jobs[idx]
                jobs[idx].state = .working(0)
                var temp: URL?
                var scoped: URL?
                do {
                    let src: URL
                    var outDir: URL
                    switch job.source {
                    case .photo(let item):
                        guard let pf = try await item.loadTransferable(type: PickedFile.self) else { throw err("تعذّر تحميل الفيديو من الصور") }
                        src = pf.url; temp = pf.url
                        outDir = Self.appFolder(job.name)
                    case .file(let u, let isTemp):
                        if u.startAccessingSecurityScopedResource() { scoped = u }
                        src = u
                        if isTemp { temp = u }
                        outDir = Self.appFolder(job.name)
                        #if os(macOS)
                        if !isTemp { outDir = u.deletingLastPathComponent().appendingPathComponent(job.name + "-مقسم") }
                        #endif
                    }
                    jobs[idx].size = VideoCompressor.fileSize(src)
                    // مجلد غير قابل للكتابة: نرجع لمجلد التطبيق
                    if (try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)) == nil {
                        outDir = Self.appFolder(job.name)
                    }
                    let i = idx
                    let parts = try await VideoSplitter.split(src, maxBytes: limit, outDir: outDir, baseName: job.name, flag: f) { p in
                        Task { @MainActor in if case .working = self.jobs[i].state { self.jobs[i].state = .working(p) } }
                    }
                    if photos {
                        for p in parts {
                            guard await CompressQueue.saveToPhotos(p, like: job.assetID) else { throw err("تعذّر الحفظ في الصور، اسمح للتطبيق بالوصول") }
                        }
                        for p in parts { try? FileManager.default.removeItem(at: p) }
                        try? FileManager.default.removeItem(at: outDir)
                        jobs[idx].where_ = "حُفظت الأجزاء في الصور"
                    } else {
                        jobs[idx].folder = outDir
                        #if os(macOS)
                        jobs[idx].where_ = "في المجلد: \(outDir.lastPathComponent)"
                        #else
                        jobs[idx].where_ = "في الملفات: على هذا الآيفون ← لقطة ← مقاطع مقسمة ← \(job.name)"
                        #endif
                    }
                    jobs[idx].state = .done(parts.count)
                    Diag.shared.log("تقسيم: \(job.name) ← \(parts.count) أجزاء، حد \(mb) ميجا")
                } catch is CancellationError {
                    jobs[idx].state = .waiting
                } catch {
                    jobs[idx].state = .failed(error.localizedDescription)
                    Diag.shared.log("تقسيم الفيديو: \(error)")
                }
                scoped?.stopAccessingSecurityScopedResource()
                if let temp { try? FileManager.default.removeItem(at: temp) }
            }
        }
    }

    private func err(_ m: String) -> NSError { NSError(domain: "laqta", code: 92, userInfo: [NSLocalizedDescriptionKey: m]) }
}

/// «تقسيم الفيديو حسب الحجم»: فيديو كبير ← أجزاء متتالية كل جزء بالحجم اللي تختاره، بنفس الجودة
struct SplitView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var q = SplitQueue()
    @State private var picks: [PhotosPickerItem] = []
    @State private var showFiles = false
    @State private var custom = ""
    private let presets: [Double] = [25, 40, 50, 100, 200, 500]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SheetHeader(title: "تقسيم الفيديو حسب الحجم") { q.cancel(); dismiss() }
            Text("اختر الحجم الأقصى لكل جزء، ويقسم الفيديو إلى أجزاء متتالية بنفس الجودة تماماً بدون إعادة ترميز. مثال: فيديو 1 جيجا بحد 200 ميجا يطلع 5 أجزاء أو 6.")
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
            Text("أو اسحب الفيديوهات وأفلتها هنا").font(.caption).foregroundStyle(Theme.text2)

            Text("حجم كل جزء (ميجابايت)").font(.subheadline.bold())
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(presets, id: \.self) { v in
                        Button { q.mb = v; custom = "" } label: {
                            Text("\(Int(v))").font(.subheadline.bold()).frame(minWidth: 46).padding(.vertical, 8).padding(.horizontal, 6)
                                .background(q.mb == v && custom.isEmpty ? Theme.accent : Theme.panel2, in: Capsule())
                                .foregroundStyle(q.mb == v && custom.isEmpty ? Color.black : Color.white)
                        }
                        .buttonStyle(.plain)
                    }
                    TextField("حجم آخر", text: $custom)
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif
                        .frame(width: 90).padding(.vertical, 8).padding(.horizontal, 10)
                        .background(Theme.panel2, in: Capsule())
                        .onChange(of: custom) { t in
                            let v = Double(t.replacingOccurrences(of: ",", with: ".")) ?? 0
                            if v >= 1 { q.mb = v }
                        }
                }
            }
            .disabled(q.running)

            Toggle("احفظ الأجزاء في الصور", isOn: $q.toPhotos).font(.subheadline).tint(Theme.accent).disabled(q.running)

            ScrollView {
                LazyVStack(spacing: 8) { ForEach(q.jobs) { row($0) } }
            }

            HStack(spacing: 10) {
                if q.running {
                    Button(role: .cancel) { q.cancel() } label: { Text("إيقاف").frame(maxWidth: .infinity).padding(.vertical, 8) }
                        .buttonStyle(.bordered)
                } else {
                    Button { q.start() } label: {
                        Label("ابدأ التقسيم", systemImage: "scissors").bold().frame(maxWidth: .infinity).padding(.vertical, 8)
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
        .dropFiles(copy: false) { urls in
            let temp = !Platform.isMac
            q.add(files: urls, temp: temp)
        }
        .onChange(of: picks) { items in q.add(photos: items); picks = [] }
        .filePicker(isPresented: $showFiles, types: [.movie, .video, .audiovisualContent, .mpeg4Movie, .quickTimeMovie]) { urls in
            do { q.add(files: urls) }
        }
        .onDisappear { q.cancel() }
        .task {
            let a = ProcessInfo.processInfo.arguments
            if let i = a.firstIndex(of: "-demoSplitFile"), i + 1 < a.count {
                if let k = a.firstIndex(of: "-demoSplitMB"), k + 1 < a.count, let v = Double(a[k + 1]) { q.mb = v; custom = a[k + 1] }
                q.toPhotos = false
                q.add(files: [URL(fileURLWithPath: a[i + 1])])
                if a.contains("-demoSplitRun") { q.start() }
            }
        }
    }

    private func row(_ j: SplitQueue.Job) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon(j.state)).foregroundStyle(color(j.state)).font(.system(size: 20))
            VStack(alignment: .leading, spacing: 3) {
                Text(j.name).font(.subheadline.bold()).lineLimit(1)
                Text(detail(j)).font(.caption).foregroundStyle(Theme.text2).fixedSize(horizontal: false, vertical: true)
                if case .working(let p) = j.state { ProgressView(value: p).tint(Theme.accent) }
                #if os(macOS)
                if let f = j.folder {
                    Button("إظهار في فايندر") { NSWorkspace.shared.activateFileViewerSelecting([f]) }.font(.caption)
                }
                #endif
            }
            Spacer()
        }
        .padding(12)
        .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 12))
    }

    private func detail(_ j: SplitQueue.Job) -> String {
        let size = j.size > 0 ? CompressQueue.mb(j.size) : ""
        switch j.state {
        case .waiting:
            if let n = q.estimate(j) { return "\(size) ← نحو \(n) أجزاء" }
            return "جاهز"
        case .working(let p): return "جارٍ التقسيم… \(Int(p * 100))%"
        case .done(let n): return "تم: \(n) أجزاء. " + (j.where_ ?? "")
        case .failed(let m): return m
        }
    }

    private func icon(_ s: SplitQueue.State) -> String {
        switch s {
        case .waiting: return "film"
        case .working: return "scissors"
        case .done: return "checkmark.circle.fill"
        case .failed: return "exclamationmark.triangle.fill"
        }
    }

    private func color(_ s: SplitQueue.State) -> Color {
        switch s {
        case .done: return Theme.accent
        case .failed: return .orange
        default: return Theme.text2
        }
    }
}
