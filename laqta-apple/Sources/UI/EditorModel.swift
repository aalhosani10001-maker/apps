import SwiftUI
import AVFoundation

/// حالة المحرر: المشروع، المشغّل، التحديد، والتراجع.
@MainActor
final class EditorModel: ObservableObject {
    @Published var project: Project
    @Published var currentTime: Double = 0
    @Published var isPlaying = false
    enum Selection: Hashable { case clip(UUID), text(UUID), audio(UUID), sticker(UUID), layer(UUID) }
    /// تحديد عدة عناصر معاً (زر الأوامر أو السحب بالماوس أو وضع التحديد)
    @Published var multi: Set<Selection> = []
    @Published var multiMode = false
    @Published var sel: Selection?
    /// المقطع المحدد (اختصار)
    var selectedID: UUID? {
        get { if case .clip(let id) = sel { return id }; return nil }
        set { sel = newValue.map { .clip($0) } }
    }
    @Published var textSizes: [UUID: CGSize] = [:]
    @Published var pps: CGFloat = 60          // نقاط لكل ثانية في الخط الزمني
    @Published var renderRatio: CGFloat = 9.0 / 16.0
    @Published var errorText: String?
    @Published var busy = false
    @Published var lastSaved: Date?
    @Published var aiTitle: String?
    @Published var aiProgress = 0.0
    var aiTask: Task<Void, Never>?
    /// صورة ثابتة للإطار الحالي وهو متوقف (أوضح وأسرع من انتظار المشغّل)
    @Published var poster: CGImage?
    private var posterGen: AVAssetImageGenerator?
    private var posterTask: Task<Void, Never>?
    /// أثناء سحب طرف البداية: إزاحة بصرية حتى لا يقفز الخط الزمني
    @Published private(set) var leadTrim: (id: UUID, origin: Clip)?

    let player = AVPlayer()
    let store: ProjectStore
    var undoStack: [Project] = []
    var redoStack: [Project] = []
    var itemOrigin: (text: TextItem?, audio: AudioItem?, sticker: StickerItem?, layer: LayerClip?)?
    private var trimOrigin: Clip?
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var rebuildTask: Task<Void, Never>?
    private var isSeeking = false
    private var pendingSeek: Double?

    init(project: Project, store: ProjectStore) {
        self.project = project
        self.store = store
        Diag.shared.log("إنشاء نموذج المحرر \(project.clips.count)")
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 30),
                                                      queue: .main) { @Sendable [weak self] t in
            Task { @MainActor in
                guard let self, self.isPlaying else { return }
                self.currentTime = min(t.seconds, self.project.duration)
            }
        }
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime,
                                                             object: nil, queue: .main) { @Sendable [weak self] n in
            Task { @MainActor in
                guard let self, (n.object as? AVPlayerItem) === self.player.currentItem else { return }
                self.isPlaying = false
                self.currentTime = self.project.duration
                self.refreshPoster(delay: 0)
            }
        }
        rebuild()
    }

    /// حفظ تلقائي: يُستدعى بعد كل تعديل وعند الخروج من المشروع أو من التطبيق
    func saveNow() {
        store.save(project)
        lastSaved = Date()
    }

    func close() {
        saveNow()
        player.pause()
        if let o = timeObserver { player.removeTimeObserver(o); timeObserver = nil }
        if let o = endObserver { NotificationCenter.default.removeObserver(o); endObserver = nil }
        player.replaceCurrentItem(with: nil)
    }

    var mediaFolder: URL { store.mediaFolder(project.id) }
    func mediaURL(_ file: String) -> URL { mediaFolder.appendingPathComponent(file) }
    var selectedIndex: Int? { project.clips.firstIndex { $0.id == selectedID } }
    var selectedClip: Clip? { selectedIndex.map { project.clips[$0] } }
    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }

    // MARK: المعاينة

    func rebuild() {
        rebuildTask?.cancel()
        let p = project
        let folder = mediaFolder
        rebuildTask = Task {
            guard !p.clips.isEmpty else {
                player.replaceCurrentItem(with: nil)
                return
            }
            do {
                let built = try await CompositionBuilder.make(project: p, mediaFolder: folder, shortSide: 720, fps: 30)
                if Task.isCancelled { return }
                textSizes = built.textSizes
                let item = AVPlayerItem(asset: built.asset)
                item.videoComposition = built.videoComposition
                item.audioMix = built.audioMix
                renderRatio = built.renderSize.width / max(1, built.renderSize.height)
                Diag.shared.log("معاينة جاهزة \(Int(built.renderSize.width))×\(Int(built.renderSize.height))")
                let wasPlaying = isPlaying
                player.replaceCurrentItem(with: item)
                currentTime = min(currentTime, p.duration)
                // انتظار جاهزية المقطع قبل البحث حتى تظهر الصورة وهو متوقف
                for _ in 0..<60 where item.status != .readyToPlay {
                    if Task.isCancelled || item.status == .failed { break }
                    try? await Task.sleep(nanoseconds: 50_000_000)
                }
                if let e = item.error { Diag.shared.log("خطأ المعاينة: \(e)") }
                let g = AVAssetImageGenerator(asset: built.asset)
                g.videoComposition = built.videoComposition
                g.maximumSize = CGSize(width: 900, height: 900)
                g.requestedTimeToleranceBefore = .zero
                g.requestedTimeToleranceAfter = .zero
                posterGen = g
                seekNow(currentTime)
                refreshPoster(delay: 0)
                if wasPlaying { player.play() }
                errorText = nil
            } catch {
                Diag.shared.log("فشل تجهيز المعاينة: \(error)")
                errorText = error.localizedDescription
            }
        }
    }

    func togglePlay() {
        if isPlaying { pause(); return }
        guard player.currentItem != nil else { return }
        if currentTime >= project.duration - 0.05 { currentTime = 0; seekNow(0) }
        isPlaying = true
        poster = nil
        player.play()
    }

    func pause() {
        let was = isPlaying
        isPlaying = false
        player.pause()
        if was { currentTime = min(player.currentTime().seconds, project.duration); refreshPoster(delay: 0) }
    }

    func refreshPoster(delay: UInt64 = 120) {
        posterTask?.cancel()
        guard let g = posterGen else { poster = nil; return }
        let t = min(currentTime, max(0, project.duration - 0.04))
        posterTask = Task {
            if delay > 0 { try? await Task.sleep(nanoseconds: delay * 1_000_000) }
            if Task.isCancelled { return }
            if let img = try? await g.image(at: CMTime(seconds: t, preferredTimescale: 600)).image,
               !Task.isCancelled, !isPlaying {
                poster = img
            }
        }
    }

    /// التمرير على الخط الزمني: بحث متتابع بدون تراكم
    func scrub(to t: Double) {
        if isPlaying { pause() }
        currentTime = min(max(0, t), project.duration)
        refreshPoster()
        if isSeeking { pendingSeek = currentTime; return }
        seekNow(currentTime)
    }

    func seekNow(_ t: Double) {
        isSeeking = true
        player.seek(to: CMTime(seconds: t, preferredTimescale: 600),
                    toleranceBefore: .zero, toleranceAfter: .zero) { @Sendable [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.isSeeking = false
                if let p = self.pendingSeek {
                    self.pendingSeek = nil
                    self.seekNow(p)
                }
            }
        }
    }

    // MARK: التعديل مع التراجع

    func mutate(_ f: (inout Project) -> Void) {
        undoStack.append(project)
        if undoStack.count > 60 { undoStack.removeFirst() }
        redoStack.removeAll()
        f(&project)
        saveNow()
        rebuild()
    }

    func undo() {
        guard let p = undoStack.popLast() else { return }
        redoStack.append(project)
        project = p
        dropStaleSelection()
        saveNow()
        rebuild()
    }

    func dropStaleSelection() {
        switch sel {
        case .clip(let id): if !project.clips.contains(where: { $0.id == id }) { sel = nil }
        case .text(let id): if !project.texts.contains(where: { $0.id == id }) { sel = nil }
        case .audio(let id): if !project.audios.contains(where: { $0.id == id }) { sel = nil }
        case .sticker(let id): if !project.stickers.contains(where: { $0.id == id }) { sel = nil }
        case .layer(let id): if !project.layers.contains(where: { $0.id == id }) { sel = nil }
        case .none: break
        }
    }

    func redo() {
        guard let p = redoStack.popLast() else { return }
        undoStack.append(project)
        project = p
        dropStaleSelection()
        saveNow()
        rebuild()
    }

    // MARK: أوامر المقاطع

    /// تقسيم المقطع المحدد (أو الذي تحت المؤشر) عند المؤشر
    func split() {
        guard let loc = project.locate(currentTime) else { return }
        let i = loc.index, local = loc.local
        let c = project.clips[i]
        guard local > 0.1, local < c.duration - 0.1 else { return }
        let cut = c.start + local * c.speed
        var a = c, b = c.copyWithNewID()
        a.end = cut
        b.start = cut
        mutate { p in
            p.clips[i] = a
            p.clips.insert(b, at: i + 1)
        }
        selectedID = b.id
    }

    func deleteSelected() {
        guard let i = selectedIndex else { return }
        mutate { $0.clips.remove(at: i) }
        selectedID = nil
        currentTime = min(currentTime, project.duration)
    }

    func duplicateSelected() {
        guard let i = selectedIndex else { return }
        let copy = project.clips[i].copyWithNewID()
        mutate { $0.clips.insert(copy, at: i + 1) }
        selectedID = copy.id
    }

    /// نقل المقطع المحدد: -1 للأمام (أبكر)، +1 للخلف (أبعد)
    func moveSelected(_ dir: Int) {
        guard let i = selectedIndex else { return }
        let j = i + dir
        guard j >= 0, j < project.clips.count else { return }
        mutate { $0.clips.swapAt(i, j) }
        currentTime = project.starts[j]
        seekNow(currentTime)
    }

    func updateSelected(_ f: (inout Clip) -> Void) {
        guard let i = selectedIndex else { return }
        var c = project.clips[i]
        f(&c)
        guard c != project.clips[i] else { return }
        mutate { $0.clips[i] = c }
    }

    func setAspect(_ a: AspectRatio) {
        guard a != project.aspect else { return }
        mutate { $0.aspect = a }
    }

    func addClips(_ clips: [Clip]) {
        guard !clips.isEmpty else { return }
        let at = selectedIndex.map { $0 + 1 } ?? project.locate(currentTime).map { $0.index + 1 } ?? project.clips.count
        mutate { $0.clips.insert(contentsOf: clips, at: min(at, $0.clips.count)) }
        selectedID = clips.first?.id
    }

    // MARK: قص الأطراف بالسحب

    func trimChanged(id: UUID, leading: Bool, dx: CGFloat) {
        guard let i = project.clips.firstIndex(where: { $0.id == id }) else { return }
        if trimOrigin == nil {
            trimOrigin = project.clips[i]
            undoStack.append(project)
            redoStack.removeAll()
            pause()
        }
        guard let o = trimOrigin else { return }
        var c = project.clips[i]
        let ds = Double(dx / pps) * o.speed
        let minLen = 0.1 * o.speed
        if leading {
            c.start = min(max(0, o.start + ds), o.end - minLen)
            leadTrim = (id, o)
        } else {
            c.end = max(min(o.sourceDuration, o.end + ds), o.start + minLen)
        }
        // التصاق الطرف بالمؤشر
        if i < project.placements.count {
            let st = project.placements[i].start
            let tol = Double(10 / pps)
            if leading {
                let edge = st + (c.start - o.start) / o.speed
                if abs(edge - currentTime) < tol { c.start = min(max(0, o.start + (currentTime - st) * o.speed), o.end - minLen) }
            } else {
                let edge = st + (c.end - c.start) / o.speed
                if abs(edge - currentTime) < tol { c.end = max(min(o.sourceDuration, c.start + (currentTime - st) * o.speed), o.start + minLen) }
            }
        }
        project.clips[i] = c
    }

    func trimEnded() {
        guard trimOrigin != nil else { return }
        trimOrigin = nil
        leadTrim = nil
        currentTime = min(currentTime, project.duration)
        saveNow()
        rebuild()
    }

    /// مواضع المقاطع للرسم (مع تثبيت الطرف الأيمن أثناء سحب البداية)
    func layout() -> [UUID: (x: Double, w: Double)] {
        var out: [UUID: (x: Double, w: Double)] = [:]
        var base = project
        if let lt = leadTrim, let i = base.clips.firstIndex(where: { $0.id == lt.id }) {
            base.clips[i] = lt.origin
        }
        let ps = base.placements
        for (i, c) in project.clips.enumerated() where i < ps.count {
            var x = ps[i].start
            if let lt = leadTrim, lt.id == c.id { x += (c.start - lt.origin.start) / c.speed }
            out[c.id] = (x, c.duration)
        }
        return out
    }
}
