import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct EditorView: View {
    @StateObject var m: EditorModel
    /// لا نستخدم الإغلاق من البيئة ولا مراقبة المخزن هنا: مع التنقل يسببان حلقة تحديث لا تنتهي
    let onClose: () -> Void
    private var store: ProjectStore { m.store }

    enum SheetKind: Identifiable, Equatable {
        case speed, volume, aspect, export, color
        case transition(Int), text(UUID), audio(UUID)
        var id: String {
            switch self {
            case .speed: return "speed"
            case .volume: return "volume"
            case .aspect: return "aspect"
            case .export: return "export"
            case .color: return "color"
            case .transition(let i): return "tr\(i)"
            case .text(let u): return "tx\(u)"
            case .audio(let u): return "au\(u)"
            }
        }
    }
    /// ما الذي نستورده الآن: مقاطع أو موسيقى
    enum ImportMode { case clips, audio }

    @State private var sheet: SheetKind?
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var showPicker = false
    @State private var showFiles = false
    @State private var importMode = ImportMode.clips
    @State private var showAddChoice = false
    @State private var showMusicChoice = false
    @State private var showDeleteConfirm = false

    init(project: Project, store: ProjectStore, onClose: @escaping () -> Void) {
        self.onClose = onClose
        _m = StateObject(wrappedValue: EditorModel(project: project, store: store))
    }

    var body: some View {
        RenderCount.hit("المحرر")
        return VStack(spacing: 0) {
            topBar
            preview
            controls
            TimelineView(m: m) { i in m.pause(); sheet = .transition(i) }
                .frame(height: 172)
                .background(Theme.panel)
            toolbar
        }
        .background(Theme.bg.ignoresSafeArea())
        .overlay { if m.busy { BusyOverlay(text: "جارٍ الإضافة…") } }
        .sheet(item: $sheet) { s in
            Group {
                switch s {
                case .speed: SpeedSheet(m: m).presentationDetents([.height(330)])
                case .volume: VolumeSheet(m: m).presentationDetents([.height(280)])
                case .aspect: AspectSheet(m: m).presentationDetents([.height(260)])
                case .color: ColorSheet(m: m).presentationDetents([.medium, .large])
                case .transition(let i): TransitionSheet(m: m, index: i).presentationDetents([.height(330)])
                case .text(let id): TextSheet(m: m, id: id).presentationDetents([.medium, .large])
                case .audio(let id): AudioSheet(m: m, id: id).presentationDetents([.height(330)])
                case .export: ExportView(project: m.project).environmentObject(store)
                }
            }
            .preferredColorScheme(.dark)
            #if os(macOS)
            .frame(minWidth: 480, minHeight: s == .export ? 560 : 380)
            #endif
        }
        .photosPicker(isPresented: $showPicker, selection: $pickerItems, selectionBehavior: .ordered,
                      matching: importMode == .clips ? .any(of: [.videos, .images]) : .videos,
                      preferredItemEncoding: .current)
        .fileImporter(isPresented: $showFiles,
                      allowedContentTypes: importMode == .clips ? [.movie, .image] : [.audio, .movie],
                      allowsMultipleSelection: true) { r in
            if case .success(let urls) = r { importURLs(urls) }
        }
        .onChange(of: pickerItems) { items in
            guard !items.isEmpty else { return }
            pickerItems = []
            importItems(items)
        }
        .confirmationDialog("إضافة مقطع", isPresented: $showAddChoice) {
            Button("فيديو أو صورة من الصور") { importMode = .clips; showPicker = true }
            Button("من الملفات") { importMode = .clips; showFiles = true }
            Button("إلغاء", role: .cancel) {}
        }
        .confirmationDialog("إضافة موسيقى أو صوت", isPresented: $showMusicChoice) {
            Button("ملف صوتي من الملفات") { importMode = .audio; showFiles = true }
            Button("صوت فيديو من الصور") { importMode = .audio; showPicker = true }
            Button("إلغاء", role: .cancel) {}
        }
        .confirmationDialog("حذف المقطع؟", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("حذف", role: .destructive) { m.deleteSelected() }
            Button("إلغاء", role: .cancel) {}
        }
        .onAppear { Diag.shared.log("فتح المحرر: \(m.project.clips.count) مقاطع") }
        .onDisappear { Diag.shared.log("إغلاق المحرر"); m.close() }
        .task { demoHooks() }
        #if os(iOS)
        .toolbar(.hidden, for: .navigationBar)
        #endif
    }

    // MARK: الأجزاء

    private var topBar: some View {
        HStack(spacing: 18) {
            if !Platform.isMac {
                Button { onClose() } label: { Image(systemName: "chevron.right").font(.system(size: 18, weight: .semibold)) }
            }
            Text(m.project.name).font(.subheadline).lineLimit(1).foregroundStyle(Theme.text2)
            Spacer()
            Button { m.undo() } label: { Image(systemName: "arrow.uturn.backward") }
                .disabled(!m.canUndo).keyboardShortcut("z", modifiers: .command)
            Button { m.redo() } label: { Image(systemName: "arrow.uturn.forward") }
                .disabled(!m.canRedo).keyboardShortcut("z", modifiers: [.command, .shift])
            Button { m.pause(); sheet = .export } label: {
                Text("تصدير").fontWeight(.semibold)
                    .padding(.horizontal, 16).padding(.vertical, 7)
                    .background(Theme.accent, in: Capsule())
                    .foregroundStyle(.black)
            }
            .disabled(m.project.clips.isEmpty)
            .keyboardShortcut("e", modifiers: .command)
        }
        .buttonStyle(.plain)
        .font(.system(size: 17))
        .padding(.horizontal, 16).padding(.vertical, 10)
    }

    private var preview: some View {
        ZStack {
            Color.black
            if m.project.clips.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "film.stack").font(.system(size: 40)).foregroundStyle(Theme.text2)
                    Text("أضف مقطعاً للبدء").foregroundStyle(Theme.text2)
                    Button("إضافة مقطع") { showAddChoice = true }.buttonStyle(.borderedProminent)
                }
            } else {
                ZStack {
                    PlayerSurface(player: m.player)
                    if !m.isPlaying, let p = m.poster {
                        Image(decorative: p, scale: 1).resizable().scaledToFit()
                    }
                    if !m.isPlaying, let t = m.selectedText { TextHandle(m: m, item: t) }
                }
                .aspectRatio(m.renderRatio, contentMode: .fit)
            }
            if let e = m.errorText {
                Text(e).font(.footnote).padding(10)
                    .background(Color.red.opacity(0.8), in: RoundedRectangle(cornerRadius: 8))
                    .frame(maxHeight: .infinity, alignment: .top).padding(.top, 10)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture { if m.selectedText == nil { m.togglePlay() } }
    }

    private var controls: some View {
        HStack {
            Text("\(formatTime(m.currentTime, fraction: true)) / \(formatTime(m.project.duration))")
                .font(.system(size: 12, design: .monospaced)).foregroundStyle(Theme.text2)
            Spacer()
            Button { m.togglePlay() } label: {
                Image(systemName: m.isPlaying ? "pause.fill" : "play.fill").font(.system(size: 22))
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.space, modifiers: [])
            Spacer()
            Button { m.scrub(to: 0) } label: { Image(systemName: "backward.end.fill") }
                .buttonStyle(.plain).foregroundStyle(Theme.text2)
            Button { m.scrub(to: m.project.duration) } label: { Image(systemName: "forward.end.fill") }
                .buttonStyle(.plain).foregroundStyle(Theme.text2)
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .background(Theme.bg)
    }

    private var toolbar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 2) {
                if let c = m.selectedClip {
                    clipTools(c)
                } else if let t = m.selectedText {
                    ToolButton(icon: "textformat", title: "تعديل النص") { sheet = .text(t.id) }
                    ToolButton(icon: "plus.square.on.square", title: "تكرار") { m.duplicateSelectedText() }
                    ToolButton(icon: "trash", title: "حذف", tint: .red) { m.deleteSelectedText() }
                    ToolButton(icon: "checkmark", title: "تم") { m.sel = nil }
                } else if let a = m.selectedAudio {
                    ToolButton(icon: "slider.horizontal.3", title: "الصوت") { sheet = .audio(a.id) }
                    ToolButton(icon: "scissors", title: "تقسيم") { m.splitSelectedAudio() }
                    ToolButton(icon: "trash", title: "حذف", tint: .red) { m.deleteSelectedAudio() }
                    ToolButton(icon: "checkmark", title: "تم") { m.sel = nil }
                } else {
                    ToolButton(icon: "plus.circle.fill", title: "إضافة", tint: Theme.accent) { showAddChoice = true }
                    ToolButton(icon: "textformat", title: "نص", enabled: !m.project.clips.isEmpty) {
                        m.pause(); m.addText()
                        if let t = m.selectedText { sheet = .text(t.id) }
                    }
                    ToolButton(icon: "music.note", title: "موسيقى", enabled: !m.project.clips.isEmpty) { showMusicChoice = true }
                    ToolButton(icon: "scissors", title: "تقسيم", enabled: !m.project.clips.isEmpty) { m.split() }
                        .keyboardShortcut("b", modifiers: .command)
                    ToolButton(icon: "aspectratio", title: "المقاس") { sheet = .aspect }
                }
            }
            .padding(.horizontal, 10)
        }
        .frame(height: 70)
        .background(Theme.panel)
    }

    @ViewBuilder
    private func clipTools(_ c: Clip) -> some View {
        let i = m.selectedIndex ?? 0
        ToolButton(icon: "scissors", title: "تقسيم") { m.split() }
            .keyboardShortcut("b", modifiers: .command)
        ToolButton(icon: "camera.filters", title: "الألوان") { m.pause(); sheet = .color }
        ToolButton(icon: "rectangle.on.rectangle.angled", title: "الانتقال", enabled: i < m.project.clips.count - 1) {
            m.pause(); sheet = .transition(i)
        }
        if !c.isPhoto {
            ToolButton(icon: "speedometer", title: "السرعة") { sheet = .speed }
            ToolButton(icon: c.volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill", title: "الصوت") { sheet = .volume }
        }
        ToolButton(icon: c.fill ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                   title: c.fill ? "ملاءمة" : "ملء الإطار") { m.updateSelected { $0.fill.toggle() } }
        ToolButton(icon: "plus.square.on.square", title: "تكرار") { m.duplicateSelected() }
        ToolButton(icon: "arrow.left", title: "نقل يساراً", enabled: i > 0) { m.moveSelected(-1) }
        ToolButton(icon: "arrow.right", title: "نقل يميناً", enabled: i < m.project.clips.count - 1) { m.moveSelected(1) }
        ToolButton(icon: "trash", title: "حذف", tint: .red) { showDeleteConfirm = true }
            .keyboardShortcut(.delete, modifiers: [])
    }

    // MARK: الاستيراد

    private func importItems(_ items: [PhotosPickerItem]) {
        m.busy = true
        let mode = importMode
        Task {
            if mode == .audio {
                let a = await MediaImport.audios(from: items, projectID: m.project.id, store: store)
                m.addAudios(a)
                if a.isEmpty { m.errorText = "لم يُعثر على صوت في الفيديو" }
            } else {
                let r = await MediaImport.clips(from: items, projectID: m.project.id, store: store)
                m.addClips(r.clips)
                if r.failed > 0 { m.errorText = "تعذر استيراد \(r.failed) من الملفات" }
            }
            m.busy = false
        }
    }

    private func importURLs(_ urls: [URL]) {
        m.busy = true
        let mode = importMode
        Task {
            if mode == .audio {
                let a = await MediaImport.audios(from: urls, projectID: m.project.id, store: store)
                m.addAudios(a)
                if a.count < urls.count { m.errorText = "تعذر استيراد بعض الملفات الصوتية" }
            } else {
                let r = await MediaImport.clips(from: urls, projectID: m.project.id, store: store)
                m.addClips(r.clips)
                if r.failed > 0 { m.errorText = "تعذر استيراد \(r.failed) من الملفات" }
            }
            m.busy = false
        }
    }

    /// أوامر التجربة للقطات المحاكي فقط
    private func demoHooks() {
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-demoSelect") {
            m.selectedID = m.project.clips.first?.id
            m.scrub(to: 1.2)
        }
        if args.contains("-demoText"), let t = m.project.texts.first {
            m.scrub(to: t.start + 0.8)
            m.sel = .text(t.id)
        }
        if args.contains("-demoTransition") {
            m.scrub(to: max(0, (m.project.placements.first?.end ?? 1) - 0.3))
        }
        if args.contains("-demoColor") {
            m.selectedID = m.project.clips.first?.id
            m.scrub(to: 1.0)
            Task { try? await Task.sleep(nanoseconds: 1_500_000_000); sheet = .color }
        }
        if args.contains("-demoExport") {
            Task { try? await Task.sleep(nanoseconds: 1_500_000_000); sheet = .export }
        }
    }
}

/// إطار النص المحدد فوق المعاينة: اسحبه لتغيير مكانه
struct TextHandle: View {
    @ObservedObject var m: EditorModel
    let item: TextItem

    var body: some View {
        GeometryReader { g in
            let s = m.textSizes[item.id] ?? CGSize(width: 0.4, height: 0.08)
            Canvas { ctx, size in
                let r = CGRect(x: (item.x - s.width / 2) * size.width, y: (item.y - s.height / 2) * size.height,
                               width: s.width * size.width, height: s.height * size.height)
                ctx.stroke(Path(roundedRect: r, cornerRadius: 4), with: .color(.white),
                           style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { v in
                        m.beginTextDrag()
                        m.textDragged(to: CGPoint(x: v.location.x / g.size.width, y: v.location.y / g.size.height))
                    }
                    .onEnded { _ in m.itemDragEnded() }
            )
        }
    }
}
