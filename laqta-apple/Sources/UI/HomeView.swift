import UniformTypeIdentifiers
import SwiftUI
import PhotosUI

struct HomeView: View {
    @EnvironmentObject var store: ProjectStore
    @Binding var path: [UUID]
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var showCompress = false
    @State private var showSplit = false
    @State private var showSplitTime = false
    @State private var showFiles = false
    @State private var busy = false
    @State private var actionFor: Project?
    @State private var renaming: Project?
    @State private var newName = ""
    @State private var deleting: Project?
    @State private var showSettings = false
    @State private var message: String?

    private let cols = [GridItem(.adaptive(minimum: 150, maximum: 220), spacing: 14)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                newButtons
                if !Platform.filesHint.isEmpty {
                    Text(Platform.filesHint).font(.caption).foregroundStyle(Theme.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                dropZone
                compressButton
                toolButton("تقسيم الفيديو حسب الحجم", "قسّم فيديو كبير إلى أجزاء بالحجم اللي تختاره (مثلاً 200 ميجا) بنفس الجودة", "scissors.circle.fill") { showSplit = true }
                toolButton("تقسيم الفيديو حسب الوقت", "قسّم الفيديو إلى أجزاء بالمدة اللي تختارها (15 ثانية، 30 ثانية، دقيقة…) بنفس الجودة", "timer.circle.fill") { showSplitTime = true }
                if store.projects.isEmpty {
                    Text("لا توجد مشاريع بعد. ابدأ بمشروع جديد من الأعلى.")
                        .foregroundStyle(Theme.text2).frame(maxWidth: .infinity).padding(.top, 40)
                } else {
                    Text("مشاريعي").font(.headline)
                    LazyVGrid(columns: cols, spacing: 16) {
                        ForEach(store.projects) { p in
                            ProjectCard(project: p) { path.append(p.id) } more: { actionFor = p }
                        }
                    }
                }
            }
            .padding(18)
        }
        .background(Theme.bg.ignoresSafeArea())
        .overlay { if busy { BusyOverlay(text: "جارٍ تجهيز المشروع…") } }
        // اسحب فيديوهات أو صوراً وأفلتها في أي مكان بالشاشة الرئيسية ← مشروع جديد
        .dropFiles { urls in
            let media = urls.filter { !(UTType(filenameExtension: $0.pathExtension)?.conforms(to: .audio) ?? false) }
            guard !media.isEmpty else { message = "أفلت فيديوهات أو صوراً لبدء مشروع"; return }
            createFrom { pid in await MediaImport.clips(from: media, projectID: pid, store: store) }
        }
        .onChange(of: pickerItems) { items in
            guard !items.isEmpty else { return }
            pickerItems = []
            createFrom { pid in await MediaImport.clips(from: items, projectID: pid, store: store) }
        }
        .filePicker(isPresented: $showFiles, types: [.movie, .video, .audiovisualContent, .image]) { urls in
            do {
                createFrom { pid in await MediaImport.clips(from: urls, projectID: pid, store: store) }
            }
        }
        .confirmationDialog(actionFor?.name ?? "", isPresented: Binding(get: { actionFor != nil }, set: { if !$0 { actionFor = nil } }),
                            titleVisibility: .visible, presenting: actionFor) { p in
            Button("فتح") { path.append(p.id) }
            Button("إعادة التسمية") { newName = p.name; renaming = p }
            Button("نسخة مكررة") { store.duplicate(p.id) }
            Button("حذف", role: .destructive) { deleting = p }
            Button("إلغاء", role: .cancel) {}
        }
        .alert("إعادة التسمية", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("اسم المشروع", text: $newName)
            Button("حفظ") { if let p = renaming { store.rename(p.id, to: newName) } }
            Button("إلغاء", role: .cancel) {}
        }
        .alert("حذف المشروع نهائياً؟", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            Button("حذف", role: .destructive) { if let p = deleting { store.delete(p.id) } }
            Button("إلغاء", role: .cancel) {}
        }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("حسناً", role: .cancel) {}
        }
        .task {
            let a = ProcessInfo.processInfo.arguments
            if a.contains("-demoCompress") { showCompress = true }
            if a.contains("-demoSplitTime") { showSplitTime = true } else if a.contains("-demoSplit") { showSplit = true }
        }
        .sheet(isPresented: $showSplitTime) {
            SplitView(byTime: true).presentationDetents([.large])
            #if os(macOS)
                .frame(minWidth: 520, minHeight: 640)
            #endif
        }
        .sheet(isPresented: $showSplit) {
            SplitView().presentationDetents([.large])
            #if os(macOS)
                .frame(minWidth: 520, minHeight: 640)
            #endif
        }
        .sheet(isPresented: $showCompress) {
            CompressView().presentationDetents([.large])
            #if os(macOS)
                .frame(minWidth: 520, minHeight: 640)
            #endif
        }
        .sheet(isPresented: $showSettings) {
            SettingsView().environmentObject(store).preferredColorScheme(.dark)
                #if os(macOS)
                .frame(minWidth: 480, minHeight: 520)
                #endif
        }
        #if os(iOS)
        .toolbar(.hidden, for: .navigationBar)
        #endif
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("لقطة").font(.system(size: 34, weight: .heavy))
                Text("محرر فيديو بسيط وسريع").font(.subheadline).foregroundStyle(Theme.text2)
            }
            Spacer()
            Button { showSettings = true } label: {
                Image(systemName: "gearshape").font(.system(size: 20)).foregroundStyle(Theme.text2)
            }
            .buttonStyle(.plain)
        }
    }

    private var newButtons: some View {
        HStack(spacing: 12) {
            PhotosPicker(selection: $pickerItems, selectionBehavior: .ordered, matching: .any(of: [.videos, .images]),
                         preferredItemEncoding: .current) {
                bigButton("مشروع جديد", "plus", filled: true)
            }
            .buttonStyle(.plain)
            Button { showFiles = true } label: { bigButton("من الملفات", "folder", filled: false) }
                .buttonStyle(.plain)
        }
    }

    /// منطقة الإفلات: اسحب الملفات هنا بدل الاختيار
    private var dropZone: some View {
        VStack(spacing: 6) {
            Image(systemName: "square.and.arrow.down.on.square").font(.system(size: 26)).foregroundStyle(Theme.accent)
            Text("اسحب الفيديوهات والصور وأفلتها هنا").font(.subheadline.bold())
            Text("تفتح مشروعاً جديداً مباشرة").font(.caption).foregroundStyle(Theme.text2)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 18)
        .background(RoundedRectangle(cornerRadius: 16).stroke(Theme.text2.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [8, 5])))
    }

    /// أداة ضغط الفيديو (عدة فيديوهات مرة واحدة)
    private var compressButton: some View {
        toolButton("ضغط الفيديو", "صغّر حجم فيديوهاتك دفعة واحدة بدون فرق ملحوظ في الجودة", "arrow.down.right.and.arrow.up.left.circle.fill") { showCompress = true }
    }

    private func toolButton(_ title: String, _ sub: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.system(size: 28)).foregroundStyle(Theme.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline)
                    Text(sub).font(.caption).foregroundStyle(Theme.text2)
                }
                Spacer()
                Image(systemName: "chevron.left").foregroundStyle(Theme.text2)
            }
            .padding(14)
            .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }

    private func bigButton(_ t: String, _ icon: String, filled: Bool) -> some View {
        VStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 26, weight: .semibold))
            Text(t).font(.headline)
        }
        .frame(maxWidth: .infinity).frame(height: 104)
        .foregroundStyle(filled ? Color.black : Color.white)
        .background(filled ? Theme.accent : Theme.panel2, in: RoundedRectangle(cornerRadius: 16))
    }

    private func createFrom(_ load: @escaping (UUID) async -> (clips: [Clip], failed: Int)) {
        busy = true
        Task {
            var p = store.create()
            let r = await load(p.id)
            busy = false
            if r.clips.isEmpty {
                store.delete(p.id)
                message = "تعذر استيراد الفيديو"
                return
            }
            p.clips = r.clips
            store.save(p)
            if r.failed > 0 { message = "تعذر استيراد \(r.failed) من الملفات" }
            path.append(p.id)
        }
    }
}

struct ProjectCard: View {
    @EnvironmentObject var store: ProjectStore
    let project: Project
    let open: () -> Void
    let more: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .bottomLeading) {
                Theme.panel2
                if let c = project.clips.first {
                    ThumbTile(url: store.mediaURL(project.id, c.fileName), time: c.start + 0.5)
                } else {
                    Image(systemName: "film").font(.largeTitle).foregroundStyle(Theme.text2)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                Text(formatTime(project.duration)).font(.caption2.monospacedDigit())
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Color.black.opacity(0.6), in: Capsule())
                    .padding(6).ltr()
            }
            .aspectRatio(3.0 / 4.0, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
            .onTapGesture(perform: open)

            HStack {
                Text(project.name).font(.footnote).lineLimit(1)
                Spacer(minLength: 4)
                Button(action: more) {
                    Image(systemName: "ellipsis").frame(width: 30, height: 24).contentShape(Rectangle())
                }
                .buttonStyle(.plain).foregroundStyle(Theme.text2)
            }
        }
    }
}
