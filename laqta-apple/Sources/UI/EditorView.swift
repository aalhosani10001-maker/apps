import SwiftUI
import PhotosUI


struct EditorView: View {
    @StateObject var m: EditorModel
    /// لا نستخدم الإغلاق من البيئة ولا مراقبة المخزن هنا: مع التنقل يسببان حلقة تحديث لا تنتهي
    let onClose: () -> Void
    private var store: ProjectStore { m.store }

    enum SheetKind: String, Identifiable { case speed, volume, aspect, export; var id: String { rawValue } }
    @State private var sheet: SheetKind?
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var showPicker = false
    @State private var showFiles = false
    @State private var showAddChoice = false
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
            TimelineView(m: m)
                .frame(height: 128)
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
                case .export: ExportView(project: m.project).environmentObject(store)
                }
            }
            .preferredColorScheme(.dark)
            #if os(macOS)
            .frame(minWidth: 460, minHeight: s == .export ? 560 : 300)
            #endif
        }
        .photosPicker(isPresented: $showPicker, selection: $pickerItems, selectionBehavior: .ordered,
                      matching: .videos, preferredItemEncoding: .current)
        .fileImporter(isPresented: $showFiles, allowedContentTypes: [.movie], allowsMultipleSelection: true) { r in
            if case .success(let urls) = r { importURLs(urls) }
        }
        .onChange(of: pickerItems) { items in
            guard !items.isEmpty else { return }
            pickerItems = []
            importItems(items)
        }
        .confirmationDialog("إضافة مقطع", isPresented: $showAddChoice) {
            Button("من الصور") { showPicker = true }
            Button("من الملفات") { showFiles = true }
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
        .onTapGesture { m.togglePlay() }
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
                    ToolButton(icon: "scissors", title: "تقسيم") { m.split() }
                        .keyboardShortcut("b", modifiers: .command)
                    ToolButton(icon: "speedometer", title: "السرعة") { sheet = .speed }
                    ToolButton(icon: c.volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill", title: "الصوت") { sheet = .volume }
                    ToolButton(icon: c.fill ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                               title: c.fill ? "ملاءمة" : "ملء الإطار") { m.updateSelected { $0.fill.toggle() } }
                    ToolButton(icon: "plus.square.on.square", title: "تكرار") { m.duplicateSelected() }
                    ToolButton(icon: "arrow.left", title: "نقل يساراً", enabled: (m.selectedIndex ?? 0) > 0) { m.moveSelected(-1) }
                    ToolButton(icon: "arrow.right", title: "نقل يميناً",
                               enabled: (m.selectedIndex ?? 0) < m.project.clips.count - 1) { m.moveSelected(1) }
                    ToolButton(icon: "trash", title: "حذف", tint: .red) { showDeleteConfirm = true }
                        .keyboardShortcut(.delete, modifiers: [])
                } else {
                    ToolButton(icon: "plus.circle.fill", title: "إضافة", tint: Theme.accent) { showAddChoice = true }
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

    // MARK: الاستيراد

    private func importItems(_ items: [PhotosPickerItem]) {
        m.busy = true
        Task {
            let r = await MediaImport.clips(from: items, projectID: m.project.id, store: store)
            m.addClips(r.clips)
            m.busy = false
            if r.failed > 0 { m.errorText = "تعذر استيراد \(r.failed) من الملفات" }
        }
    }

    private func importURLs(_ urls: [URL]) {
        m.busy = true
        Task {
            let r = await MediaImport.clips(from: urls, projectID: m.project.id, store: store)
            m.addClips(r.clips)
            m.busy = false
            if r.failed > 0 { m.errorText = "تعذر استيراد \(r.failed) من الملفات" }
        }
    }

    /// أوامر التجربة للقطات المحاكي فقط
    private func demoHooks() {
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-demoSelect") {
            m.selectedID = m.project.clips.first?.id
            m.scrub(to: 1.2)
        }
        if args.contains("-demoExport") {
            Task { try? await Task.sleep(nanoseconds: 1_500_000_000); sheet = .export }
        }
    }
}
