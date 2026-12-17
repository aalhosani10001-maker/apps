import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct EditorView: View {
    @StateObject var m: EditorModel
    @Environment(\.scenePhase) private var phase
    /// لا نستخدم الإغلاق من البيئة ولا مراقبة المخزن هنا: مع التنقل يسببان حلقة تحديث لا تنتهي
    let onClose: () -> Void
    private var store: ProjectStore { m.store }

    enum SheetKind: Identifiable, Equatable {
        case speed, volume, aspect, export, color, transform, voice, ai, music, captions
        case transition(Int), text(UUID), audio(UUID), sticker(UUID), layer(UUID)
        var id: String {
            switch self {
            case .speed: return "speed"
            case .volume: return "volume"
            case .aspect: return "aspect"
            case .export: return "export"
            case .color: return "color"
            case .transform: return "transform"
            case .voice: return "voice"
            case .ai: return "ai"
            case .music: return "music"
            case .captions: return "captions"
            case .sticker(let u): return "st\(u)"
            case .layer(let u): return "ly\(u)"
            case .transition(let i): return "tr\(i)"
            case .text(let u): return "tx\(u)"
            case .audio(let u): return "au\(u)"
            }
        }
    }
    /// ما الذي نستورده الآن: مقاطع أو موسيقى
    enum ImportMode { case clips, audio, sticker, layer }

    @State private var sheet: SheetKind?
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var showPicker = false
    @State private var showFiles = false
    @State private var importMode = ImportMode.clips
    @State private var showAddChoice = false
    @State private var showMusicChoice = false
    @State private var showDeleteConfirm = false
    @State private var showStickerChoice = false
    @State private var showLayerChoice = false
    @State private var dropTargeted = false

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
                .frame(height: 226)
                .background(Theme.panel)
            toolbar.background(shortcuts)
        }
        .background(Theme.bg.ignoresSafeArea())
        .overlay { if m.busy { BusyOverlay(text: "جارٍ الإضافة…") } }
        .overlay { AIProgressOverlay(m: m) }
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
                case .layer(let id): LayerSheet(m: m, id: id).presentationDetents([.height(360)])
                case .sticker(let id): StickerSheet(m: m, id: id).presentationDetents([.height(330)])
                case .transform: TransformSheet(m: m).presentationDetents([.height(380)])
                case .ai: AISheet(m: m).presentationDetents([.medium, .large])
                case .captions: CaptionSheet(m: m).presentationDetents([.large])
                case .music: MusicSheet(m: m).presentationDetents([.height(440), .large])
                case .voice: VoiceSheet(m: m).presentationDetents([.height(340)]).interactiveDismissDisabled()
                case .export: ExportView(project: m.project).environmentObject(store)
                }
            }
            .preferredColorScheme(.dark)
            #if os(macOS)
            .frame(minWidth: 480, minHeight: s == .export ? 560 : 380)
            #endif
        }
        .photosPicker(isPresented: $showPicker, selection: $pickerItems, selectionBehavior: .ordered,
                      matching: importMode == .clips ? .any(of: [.videos, .images]) : importMode == .sticker ? .images : .videos,
                      preferredItemEncoding: .current)
        .fileImporter(isPresented: $showFiles,
                      allowedContentTypes: (importMode == .clips || importMode == .layer) ? [.movie, .video, .audiovisualContent, .image]
                        : importMode == .sticker ? [.image] : [.audio, .movie, .audiovisualContent],
                      allowsMultipleSelection: Platform.multiFilePick) { r in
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
        } message: { Text(Platform.filesHint) }
        .confirmationDialog("إضافة موسيقى أو صوت", isPresented: $showMusicChoice) {
            Button("ألّف موسيقى جديدة (مجاناً)") { m.pause(); sheet = .music }
            Button("ملف صوتي من الملفات") { importMode = .audio; showFiles = true }
            Button("صوت فيديو من الصور") { importMode = .audio; showPicker = true }
            Button("إلغاء", role: .cancel) {}
        }
        .confirmationDialog("إضافة طبقة فوق المشهد", isPresented: $showLayerChoice) {
            Button("فيديو أو صورة من الصور") { importMode = .layer; showPicker = true }
            Button("من الملفات") { importMode = .layer; showFiles = true }
            Button("إلغاء", role: .cancel) {}
        } message: { Text(Platform.filesHint) }
        .confirmationDialog("إضافة ملصق أو شعار", isPresented: $showStickerChoice) {
            Button("صورة من الصور") { importMode = .sticker; showPicker = true }
            Button("من الملفات (يفضّل بخلفية شفافة)") { importMode = .sticker; showFiles = true }
            Button("إلغاء", role: .cancel) {}
        }
        .confirmationDialog("حذف المقطع؟", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("حذف", role: .destructive) { m.deleteSelected() }
            Button("إلغاء", role: .cancel) {}
        }
        .onDrop(of: [.fileURL], isTargeted: $dropTargeted) { providers in
            handleDrop(providers)
            return true
        }
        .overlay { if dropTargeted { RoundedRectangle(cornerRadius: 12).stroke(Theme.accent, lineWidth: 3).padding(4) } }
        .onAppear { Diag.shared.log("فتح المحرر: \(m.project.clips.count) مقاطع") }
        .onDisappear { Diag.shared.log("إغلاق المحرر"); m.close() }
        // حفظ عند ترك التطبيق أو إغلاقه
        .onChange(of: phase) { p in if p != .active { m.pause(); m.saveNow() } }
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
            if m.lastSaved != nil {
                Label("محفوظ", systemImage: "checkmark.circle.fill")
                    .font(.caption2).foregroundStyle(Theme.accent.opacity(0.8))
                    .labelStyle(.titleAndIcon)
            }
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
                    if !m.isPlaying, let t = m.selectedText { OverlayHandle(m: m, id: t.id, x: t.x, y: t.y) }
                    if !m.isPlaying, let s = m.selectedSticker { OverlayHandle(m: m, id: s.id, x: s.x, y: s.y) }
                    if !m.isPlaying, let l = m.selectedLayer { OverlayHandle(m: m, id: l.id, x: l.x, y: l.y) }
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
        .onTapGesture { if m.selectedText == nil && m.selectedSticker == nil && m.selectedLayer == nil { m.togglePlay() } }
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
                if !m.multi.isEmpty {
                    Text("\(m.multi.count) محدد").font(.footnote.bold()).foregroundStyle(Theme.accent)
                        .padding(.horizontal, 10)
                    ToolButton(icon: "doc.on.doc", title: "نسخ") { m.copySelection() }
                    if m.canPaste { ToolButton(icon: "doc.on.clipboard", title: "لصق") { m.paste() } }
                    ToolButton(icon: "checklist", title: "تحديد الكل") { m.selectAll() }
                    ToolButton(icon: "trash", title: "حذف المحدد", tint: .red) { m.deleteMulti() }
                    ToolButton(icon: "xmark", title: "إلغاء التحديد") { m.clearSelection() }
                } else if let c = m.selectedClip {
                    clipTools(c)
                } else if let t = m.selectedText {
                    ToolButton(icon: "textformat", title: "تعديل النص") { sheet = .text(t.id) }
                    editTools
                    ToolButton(icon: "plus.square.on.square", title: "تكرار") { m.duplicateSelectedText() }
                    ToolButton(icon: "trash", title: "حذف", tint: .red) { m.deleteSelectedText() }
                    ToolButton(icon: "checkmark", title: "تم") { m.sel = nil }
                } else if let st = m.selectedSticker {
                    ToolButton(icon: "slider.horizontal.3", title: "تعديل") { sheet = .sticker(st.id) }
                    editTools
                    ToolButton(icon: "trash", title: "حذف", tint: .red) { m.deleteSelectedSticker() }
                    ToolButton(icon: "checkmark", title: "تم") { m.sel = nil }
                } else if let l = m.selectedLayer {
                    ToolButton(icon: "slider.horizontal.3", title: "الحجم والشفافية") { sheet = .layer(l.id) }
                    editTools
                    ToolButton(icon: "arrow.up.left.and.arrow.down.right", title: "ملء الشاشة") {
                        m.updateLayer(l.id) { $0.scale = 1; $0.x = 0.5; $0.y = 0.5 }
                    }
                    ToolButton(icon: "rectangle.stack", title: "إلى المسار الرئيسي") { m.layerToMain() }
                    ToolButton(icon: "plus.square.on.square", title: "تكرار") { m.duplicateSelection() }
                    ToolButton(icon: "trash", title: "حذف", tint: .red) { m.deleteSelectedLayer() }
                    ToolButton(icon: "checkmark", title: "تم") { m.sel = nil }
                } else if let a = m.selectedAudio {
                    ToolButton(icon: "slider.horizontal.3", title: "الصوت") { sheet = .audio(a.id) }
                    if a.originalFile == nil {
                        ToolButton(icon: "wand.and.stars", title: "تحسين الصوت", tint: Theme.accent) { m.enhanceAudioItem() }
                    } else {
                        ToolButton(icon: "arrow.uturn.backward", title: "الصوت الأصلي") {
                            m.updateAudio(a.id) { if let o = $0.originalFile { $0.fileName = o; $0.originalFile = nil } }
                        }
                    }
                    editTools
                    ToolButton(icon: "trash", title: "حذف", tint: .red) { m.deleteSelectedAudio() }
                    ToolButton(icon: "checkmark", title: "تم") { m.sel = nil }
                } else {
                    ToolButton(icon: "plus.circle.fill", title: "إضافة", tint: Theme.accent) { showAddChoice = true }
                    ToolButton(icon: "textformat", title: "نص", enabled: !m.project.clips.isEmpty) {
                        m.pause(); m.addText()
                        if let t = m.selectedText { sheet = .text(t.id) }
                    }
                    ToolButton(icon: "seal", title: "ملصق", enabled: !m.project.clips.isEmpty) { showStickerChoice = true }
                    ToolButton(icon: "music.note", title: "موسيقى", enabled: !m.project.clips.isEmpty) { showMusicChoice = true }
                    ToolButton(icon: "mic.fill", title: "تعليق صوتي", enabled: !m.project.clips.isEmpty) { m.pause(); sheet = .voice }
                    ToolButton(icon: "captions.bubble.fill", title: "الكلام لنص", enabled: !m.project.clips.isEmpty) { m.pause(); sheet = .captions }
                    ToolButton(icon: "scissors", title: "تقسيم", enabled: !m.project.clips.isEmpty) { m.splitAtPlayhead() }
                    ToolButton(icon: "arrow.left.to.line", title: "حذف اليسار", enabled: !m.project.clips.isEmpty) { m.trimToPlayhead(left: true) }
                    ToolButton(icon: "arrow.right.to.line", title: "حذف اليمين", enabled: !m.project.clips.isEmpty) { m.trimToPlayhead(left: false) }
                    ToolButton(icon: "rectangle.on.rectangle", title: "طبقة", enabled: !m.project.clips.isEmpty) { m.pause(); showLayerChoice = true }
                    if m.canPaste { ToolButton(icon: "doc.on.clipboard", title: "لصق") { m.paste() } }
                    ToolButton(icon: m.multiMode ? "checkmark.circle.fill" : "checkmark.circle", title: m.multiMode ? "إنهاء التحديد" : "تحديد عدة",
                               tint: m.multiMode ? Theme.accent : .white, enabled: !m.project.clips.isEmpty) {
                        if m.multiMode { m.clearSelection() } else { m.multiMode = true }
                    }
                    ToolButton(icon: "aspectratio", title: "المقاس والخلفية") { sheet = .aspect }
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
        editTools
        ToolButton(icon: "wand.and.stars", title: "الذكاء", tint: Theme.accent) { m.pause(); sheet = .ai }
        ToolButton(icon: "camera.filters", title: "الألوان") { m.pause(); sheet = .color }
        ToolButton(icon: "crop.rotate", title: "تعديل الإطار") { m.pause(); sheet = .transform }
        ToolButton(icon: "rectangle.on.rectangle.angled", title: "الانتقال", enabled: i < m.project.clips.count - 1) {
            m.pause(); sheet = .transition(i)
        }
        if !c.isPhoto {
            ToolButton(icon: "speedometer", title: "السرعة") { sheet = .speed }
            ToolButton(icon: c.volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill", title: "الصوت") { sheet = .volume }
        }
        ToolButton(icon: c.fill ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                   title: c.fill ? "ملاءمة" : "ملء الإطار") { m.updateSelected { $0.fill.toggle() } }
        if !c.isPhoto, c.volume > 0 {
            ToolButton(icon: "waveform", title: "فصل الصوت") { m.extractClipAudio() }
        }
        if !c.isPhoto {
            ToolButton(icon: "snowflake", title: "تجميد الإطار") { m.freezeFrame() }
        }
        ToolButton(icon: "plus.square.on.square", title: "تكرار") { m.duplicateSelected() }
        ToolButton(icon: "arrow.left", title: "نقل يساراً", enabled: i > 0) { m.moveSelected(-1) }
        ToolButton(icon: "arrow.right", title: "نقل يميناً", enabled: i < m.project.clips.count - 1) { m.moveSelected(1) }
        ToolButton(icon: "trash", title: "حذف", tint: .red) { showDeleteConfirm = true }
            .keyboardShortcut(.delete, modifiers: [])
    }

    /// أدوات مشتركة لأي عنصر محدد: تقسيم، حذف اليسار واليمين، نسخ
    @ViewBuilder private var editTools: some View {
        ToolButton(icon: "scissors", title: "تقسيم") { m.splitAtPlayhead() }
        ToolButton(icon: "arrow.left.to.line", title: "حذف اليسار") { m.trimToPlayhead(left: true) }
        ToolButton(icon: "arrow.right.to.line", title: "حذف اليمين") { m.trimToPlayhead(left: false) }
        ToolButton(icon: "doc.on.doc", title: "نسخ") { m.copySelection() }
        if m.canPaste { ToolButton(icon: "doc.on.clipboard", title: "لصق") { m.paste() } }
    }

    /// اختصارات لوحة المفاتيح (الماك ولوحات مفاتيح الآيباد)
    private var shortcuts: some View {
        ZStack {
            Button("") { m.splitAtPlayhead() }.keyboardShortcut("b", modifiers: .command)
            Button("") { m.trimToPlayhead(left: true) }.keyboardShortcut("q", modifiers: [])
            Button("") { m.trimToPlayhead(left: false) }.keyboardShortcut("w", modifiers: [])
            Button("") { m.copySelection() }.keyboardShortcut("c", modifiers: .command)
            Button("") { m.paste() }.keyboardShortcut("v", modifiers: .command)
            Button("") { m.duplicateSelection() }.keyboardShortcut("d", modifiers: .command)
            Button("") { m.step(-1.0 / 30) }.keyboardShortcut(.leftArrow, modifiers: [])
            Button("") { m.step(1.0 / 30) }.keyboardShortcut(.rightArrow, modifiers: [])
            Button("") { m.step(-1) }.keyboardShortcut(.leftArrow, modifiers: .shift)
            Button("") { m.step(1) }.keyboardShortcut(.rightArrow, modifiers: .shift)
            Button("") { m.zoomTimeline(1.4) }.keyboardShortcut("=", modifiers: .command)
            Button("") { m.zoomTimeline(1 / 1.4) }.keyboardShortcut("-", modifiers: .command)
            Button("") { m.scrub(to: 0) }.keyboardShortcut(.home, modifiers: [])
            Button("") { m.scrub(to: m.project.duration) }.keyboardShortcut(.end, modifiers: [])
            Button("") { m.selectAll() }.keyboardShortcut("a", modifiers: .command)
            Button("") { m.jumpToCut(next: false) }.keyboardShortcut(.upArrow, modifiers: [])
            Button("") { m.jumpToCut(next: true) }.keyboardShortcut(.downArrow, modifiers: [])
            Button("") { m.clearSelection() }.keyboardShortcut(.escape, modifiers: [])
            if m.selectedClip == nil, m.sel != nil || !m.multi.isEmpty {
                Button("") { m.deleteSelection() }.keyboardShortcut(.delete, modifiers: [])
            }
        }
        .buttonStyle(.plain)
        .frame(width: 0, height: 0)
        .opacity(0)
        .accessibilityHidden(true)
    }

    // MARK: الاستيراد

    private func importItems(_ items: [PhotosPickerItem]) {
        m.busy = true
        let mode = importMode
        Task {
            if mode == .sticker {
                for item in items {
                    if let f = try? await item.loadTransferable(type: PickedFile.self),
                       let st = try? store.addSticker(projectID: m.project.id, from: f.url) { m.addSticker(st) }
                }
            } else if mode == .audio {
                let a = await MediaImport.audios(from: items, projectID: m.project.id, store: store)
                m.addAudios(a)
                if a.isEmpty { m.errorText = "لم يُعثر على صوت في الفيديو" }
            } else {
                let r = await MediaImport.clips(from: items, projectID: m.project.id, store: store)
                if mode == .layer { m.addLayers(r.clips) } else { m.addClips(r.clips) }
                if r.failed > 0 { m.errorText = "تعذر استيراد \(r.failed) من الملفات" }
            }
            m.busy = false
        }
    }

    private func importURLs(_ urls: [URL]) {
        m.busy = true
        let mode = importMode
        Task {
            if mode == .sticker {
                for u in urls { if let st = try? store.addSticker(projectID: m.project.id, from: u) { m.addSticker(st) } }
            } else if mode == .audio {
                let a = await MediaImport.audios(from: urls, projectID: m.project.id, store: store)
                m.addAudios(a)
                if a.count < urls.count { m.errorText = "تعذر استيراد بعض الملفات الصوتية" }
            } else {
                let r = await MediaImport.clips(from: urls, projectID: m.project.id, store: store)
                if mode == .layer { m.addLayers(r.clips) } else { m.addClips(r.clips) }
                if r.failed > 0 { m.errorText = "تعذر استيراد \(r.failed) من الملفات" }
            }
            m.busy = false
        }
    }

    /// سحب ملفات وإفلاتها على المحرر (الماك والآيباد): فيديو وصور ← مقاطع، صوت ← موسيقى
    private func handleDrop(_ providers: [NSItemProvider]) {
        Task {
            var urls: [URL] = []
            for p in providers {
                let u: URL? = await withCheckedContinuation { c in
                    _ = p.loadObject(ofClass: URL.self) { url, _ in
                        guard let url else { c.resume(returning: nil); return }
                        // نسخة مؤقتة لأن الرابط قد لا يبقى صالحاً بعد الإفلات
                        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "." + url.pathExtension)
                        let ok = url.startAccessingSecurityScopedResource()
                        defer { if ok { url.stopAccessingSecurityScopedResource() } }
                        c.resume(returning: (try? FileManager.default.copyItem(at: url, to: tmp)) != nil ? tmp : nil)
                    }
                }
                if let u { urls.append(u) }
            }
            let audio = urls.filter { UTType(filenameExtension: $0.pathExtension)?.conforms(to: .audio) ?? false }
            let media = urls.filter { !audio.contains($0) }
            m.busy = true
            if !audio.isEmpty { m.addAudios(await MediaImport.audios(from: audio, projectID: m.project.id, store: store)) }
            if !media.isEmpty { m.addClips(await MediaImport.clips(from: media, projectID: m.project.id, store: store).clips) }
            m.busy = false
        }
    }

    /// أوامر التجربة للقطات المحاكي فقط
    private func demoHooks() {
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-demoMulti") {
            Task { try? await Task.sleep(nanoseconds: 1_200_000_000); m.scrub(to: 1.5); m.selectAll() }
        }
        if args.contains("-demoLayer"), let l = m.project.layers.first {
            Task { try? await Task.sleep(nanoseconds: 1_200_000_000); m.scrub(to: 1.5); m.sel = .layer(l.id) }
        }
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
        if args.contains("-demoFrame") {
            m.selectedID = m.project.clips.first?.id
            m.scrub(to: 1.0)
            Task { try? await Task.sleep(nanoseconds: 1_500_000_000); sheet = .transform }
        }
        if args.contains("-demoTextSheet"), let t = m.project.texts.first {
            m.sel = .text(t.id)
            m.scrub(to: 1.0)
            Task { try? await Task.sleep(nanoseconds: 1_500_000_000); sheet = .text(t.id) }
        }
        if args.contains("-demoAI") {
            m.selectedID = m.project.clips.first?.id
            m.scrub(to: 1.0)
            Task { try? await Task.sleep(nanoseconds: 1_500_000_000); sheet = .ai }
        }
        if args.contains("-demoColor") {
            m.selectedID = m.project.clips.first?.id
            m.scrub(to: 1.0)
            Task { try? await Task.sleep(nanoseconds: 1_500_000_000); sheet = .color }
        }
        if args.contains("-demoCaptions") {
            Task { try? await Task.sleep(nanoseconds: 1_500_000_000); sheet = .captions }
        }
        if args.contains("-demoMusic") {
            Task { try? await Task.sleep(nanoseconds: 1_500_000_000); sheet = .music }
        }
        if args.contains("-demoMusicRender") { MusicDemo.renderAll() }
        if args.contains("-demoExport") {
            Task { try? await Task.sleep(nanoseconds: 1_500_000_000); sheet = .export }
        }
    }
}

/// إطار النص أو الملصق المحدد فوق المعاينة: اسحبه لتغيير مكانه
struct OverlayHandle: View {
    @ObservedObject var m: EditorModel
    let id: UUID
    let x: Double
    let y: Double

    var body: some View {
        GeometryReader { g in
            let s = m.textSizes[id] ?? CGSize(width: 0.3, height: 0.08)
            Canvas { ctx, size in
                let r = CGRect(x: (x - s.width / 2) * size.width, y: (y - s.height / 2) * size.height,
                               width: s.width * size.width, height: s.height * size.height)
                ctx.stroke(Path(roundedRect: r, cornerRadius: 4), with: .color(.white),
                           style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { v in
                        m.beginOverlayDrag()
                        m.overlayDragged(to: CGPoint(x: v.location.x / g.size.width, y: v.location.y / g.size.height))
                    }
                    .onEnded { _ in m.itemDragEnded() }
            )
        }
    }
}
