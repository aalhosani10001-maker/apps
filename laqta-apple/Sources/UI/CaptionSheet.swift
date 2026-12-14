import SwiftUI

// MARK: أوامر الترجمة في المحرر

extension EditorModel {
    var hasBurnedCaptions: Bool { project.texts.contains { $0.caption } }

    func setCaptions(_ lines: [CaptionLine]) {
        guard lines != project.captions else { return }
        mutate { $0.captions = lines }
    }

    /// يضع الأسطر على الفيديو كنصوص (يستبدل الترجمة السابقة فقط، لا يلمس نصوصك)
    func burnCaptions(_ lines: [CaptionLine], vertical: Bool) {
        let total = project.duration
        mutate { p in
            p.texts.removeAll { $0.caption }
            for l in lines {
                let text = l.text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty, l.start < total else { continue }
                var t = TextItem()
                t.text = text
                t.start = max(0, l.start)
                t.duration = max(0.3, min(l.end, total) - t.start)
                t.y = vertical ? 0.74 : 0.86
                t.size = vertical ? 0.052 : 0.058
                t.style = .box
                t.bold = true
                t.fade = false
                t.anim = .none
                t.font = "almarai"
                t.caption = true
                p.texts.append(t)
            }
            p.captions = lines
        }
        sel = nil
    }

    func removeBurnedCaptions() { mutate { $0.texts.removeAll { $0.caption } } }

    var currentCaptionLines: [CaptionLine] { project.captionLines }
}

// MARK: حالة الاستخراج

@MainActor
final class CaptionJob: ObservableObject {
    @Published var running = false
    @Published var status = ""
    @Published var progress = 0.0
    @Published var error: String?
    private var task: Task<Void, Never>?
    private var listenStart: Date?

    func run(project: Project, mediaFolder: URL, language: SpeechLanguage, vocabulary: String, maxChars: Int,
             done: @escaping ([CaptionLine]) -> Void) {
        guard !running else { return }
        running = true; error = nil; progress = 0; status = "يجهّز صوت الفيديو…"; listenStart = nil
        Platform.keepAwake(true)
        let t0 = Date()
        task = Task {
            defer { Platform.keepAwake(false); running = false }
            do {
                let samples = try await Task.detached(priority: .userInitiated) {
                    try await SpeechAudio.samples(project: project, mediaFolder: mediaFolder)
                }.value
                let report: @Sendable (SpeechEngine.Stage) -> Void = { [weak self] st in
                    Task { @MainActor in self?.show(st) }
                }
                let segs = try await SpeechEngine.shared.transcribe(samples, language: language, vocabulary: vocabulary, report: report)
                if Task.isCancelled { return }
                let lines = CaptionBuilder.lines(from: segs, maxChars: maxChars)
                Diag.shared.log("استخراج الكلام: \(segs.count) مقطع ← \(lines.count) سطر في \(Int(Date().timeIntervalSince(t0))) ث: \(String(CaptionBuilder.plain(lines).prefix(300)))")
                if lines.isEmpty { error = "لم يُسمع كلام واضح في الفيديو" } else { done(lines) }
            } catch {
                if !Task.isCancelled {
                    Diag.shared.log("فشل استخراج الكلام: \(error)")
                    let ns = error as NSError
                    self.error = ns.domain == NSURLErrorDomain
                        ? "يحتاج اتصالاً بالإنترنت أول مرة فقط لتحميل نموذج الكلام"
                        : error.localizedDescription
                }
            }
        }
    }

    private func show(_ st: SpeechEngine.Stage) {
        switch st {
        case .downloading(let p):
            status = "تحميل نموذج الكلام لأول مرة (\(SpeechEngine.approxMB) ميجابايت)… \(Int(p * 100))%"
            progress = p * 0.5
        case .loading:
            status = "تجهيز النموذج…"
            progress = max(progress, 0.5)
        case .listening(let p):
            if listenStart == nil { listenStart = Date() }
            let sec = Int(Date().timeIntervalSince(listenStart ?? Date()))
            status = p > 0.01 ? "يستمع ويكتب… \(Int(p * 100))%" : "يستمع ويكتب… \(sec) ثانية"
            progress = max(progress, 0.55 + p * 0.45)
        }
    }

    func cancel() { task?.cancel(); task = nil; running = false; Platform.keepAwake(false) }
}

// MARK: النافذة

/// «الكلام إلى نص»: يكتب ما يُقال في الفيديو، تراجعه، ثم تضعه ترجمة أو تنسخه أو تصدّره
struct CaptionSheet: View {
    @ObservedObject var m: EditorModel
    @Environment(\.dismiss) private var dismiss
    @StateObject private var job = CaptionJob()
    @State private var lines: [CaptionLine] = []
    @State private var language = SpeechLanguage.arabic
    @AppStorage("speechVocabulary") private var vocabulary = "مدينة الشارقة للخدمات الإنسانية"
    @State private var vertical = true
    @State private var copied = false
    @State private var fileURL: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SheetHeader(title: "الكلام إلى نص") { finish(); dismiss() }
            if job.running {
                runningView
            } else if lines.isEmpty {
                setupView
            } else {
                resultView
            }
        }
        .padding(20)
        .rtl()
        .task {
            lines = m.currentCaptionLines
            let r = await CompositionBuilder.firstRatio(project: m.project, mediaFolder: m.store.mediaFolder(m.project.id))
            vertical = m.project.aspect.ratio(original: r) < 1
            if ProcessInfo.processInfo.arguments.contains("-demoCaptionsRun"), lines.isEmpty { start() }
        }
        .onDisappear { finish() }
    }

    private var setupView: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("يسمع صوت الفيديو ويكتب الكلام بدقة، على جهازك وبدون اشتراك. بعدها تراجع النص وتضعه ترجمة على الفيديو أو تنسخه أو تصدّره ملفاً.")
                .font(.footnote).foregroundStyle(Theme.text2).fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 6) {
                Text("لغة الكلام").font(.subheadline).foregroundStyle(Theme.text2)
                Picker("لغة الكلام", selection: $language) {
                    ForEach(SpeechLanguage.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden()
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("أسماء وكلمات خاصة تساعد على الكتابة الصحيحة").font(.subheadline).foregroundStyle(Theme.text2)
                TextField("مثال: أسماء الأشخاص والأماكن والجهات", text: $vocabulary)
                    .textFieldStyle(.roundedBorder)
            }
            if !SpeechEngine.isDownloaded {
                Label("أول مرة فقط: يحمّل نموذج الكلام (\(SpeechEngine.approxMB) ميجابايت) ويحتاج إنترنت. بعدها يعمل بدون إنترنت.", systemImage: "arrow.down.circle")
                    .font(.caption).foregroundStyle(Theme.text2).fixedSize(horizontal: false, vertical: true)
            }
            if let e = job.error { Text(e).font(.footnote).foregroundStyle(.red) }
            Button { start() } label: {
                Label("استخرج الكلام", systemImage: "waveform.badge.magnifyingglass").bold()
                    .frame(maxWidth: .infinity).padding(.vertical, 8)
            }
            .buttonStyle(.borderedProminent).tint(Theme.accent).foregroundStyle(.black)
            .disabled(m.project.clips.isEmpty)
            Spacer(minLength: 0)
        }
    }

    private var runningView: some View {
        VStack(spacing: 14) {
            ProgressView(value: job.progress).tint(Theme.accent)
            Text(job.status).font(.footnote).foregroundStyle(Theme.text2)
            Text("يمكنك ترك الجهاز يعمل، والنتيجة تظهر هنا").font(.caption).foregroundStyle(Theme.text2)
            Button("إلغاء", role: .cancel) { job.cancel() }
            Spacer(minLength: 0)
        }
        .padding(.top, 20)
    }

    private var resultView: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("\(lines.count) سطر · راجع النص وصحّح أي كلمة").font(.caption).foregroundStyle(Theme.text2)
                Spacer()
                Button("إعادة الاستخراج") { lines = []; m.setCaptions([]) }.font(.caption)
            }
            ScrollView {
                LazyVStack(spacing: 6) {
                    ForEach(lines) { l in
                        HStack(alignment: .top, spacing: 8) {
                            Text(formatTime(l.start)).font(.caption2.monospacedDigit()).foregroundStyle(Theme.text2)
                                .frame(width: 44).ltr().padding(.top, 8)
                            TextField("", text: textBinding(l.id), axis: .vertical)
                                .padding(8).background(Theme.panel2, in: RoundedRectangle(cornerRadius: 8))
                            Button { lines.removeAll { $0.id == l.id } } label: {
                                Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.text2)
                            }
                            .buttonStyle(.plain).padding(.top, 8)
                        }
                    }
                }
            }
            HStack(spacing: 8) {
                Button {
                    m.burnCaptions(lines, vertical: vertical)
                    dismiss()
                } label: {
                    Label(m.hasBurnedCaptions ? "حدّث الترجمة على الفيديو" : "ضعها ترجمة على الفيديو", systemImage: "captions.bubble.fill")
                        .bold().frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent).tint(Theme.accent).foregroundStyle(.black)
            }
            HStack(spacing: 8) {
                Button {
                    Platform.copy(CaptionBuilder.plain(lines))
                    copied = true
                } label: { Label(copied ? "تم النسخ" : "انسخ النص", systemImage: copied ? "checkmark" : "doc.on.doc").frame(maxWidth: .infinity) }
                .buttonStyle(.bordered)
                if let u = fileURL {
                    ShareLink(item: u) { Label("ملف الترجمة", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }
                        .buttonStyle(.bordered)
                }
                if m.hasBurnedCaptions {
                    Button(role: .destructive) { m.removeBurnedCaptions() } label: {
                        Label("احذفها من الفيديو", systemImage: "trash").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
            }
            .font(.footnote)
        }
        .onAppear { refreshFile() }
        .onChange(of: lines) { _ in copied = false; refreshFile() }
    }

    private func textBinding(_ id: UUID) -> Binding<String> {
        Binding(
            get: { lines.first { $0.id == id }?.text ?? "" },
            set: { v in if let i = lines.firstIndex(where: { $0.id == id }) { lines[i].text = v } }
        )
    }

    private func refreshFile() {
        fileURL = try? CaptionBuilder.writeFile(CaptionBuilder.srt(lines), name: "ترجمة-\(m.project.name)", ext: "srt")
    }

    private func start() {
        m.pause()
        job.run(project: m.project, mediaFolder: m.store.mediaFolder(m.project.id), language: language,
                vocabulary: vocabulary, maxChars: vertical ? 34 : 48) { result in
            lines = result
            m.setCaptions(result)
        }
    }

    private func finish() {
        if !lines.isEmpty, !m.hasBurnedCaptions { m.setCaptions(lines) }
    }
}
