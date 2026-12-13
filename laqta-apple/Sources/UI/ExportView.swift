import SwiftUI

struct ExportView: View {
    let project: Project
    @EnvironmentObject var store: ProjectStore
    @Environment(\.dismiss) private var dismiss
    @StateObject private var job = ExportJob()
    @State private var settings = ExportSettings()
    @State private var ratio: CGFloat = 9.0 / 16.0
    @State private var savedNote: String?
    @State private var showMover = false

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: "تصدير") { job.cancel(); dismiss() }
            ScrollView {
                VStack(spacing: 22) {
                    switch job.state {
                    case .idle, .failed: settingsForm
                    case .running: progressView
                    case .done(let url): doneView(url)
                    }
                }
                .padding(18)
            }
        }
        .task {
            ratio = await CompositionBuilder.firstRatio(project: project, mediaFolder: store.mediaFolder(project.id))
            if ProcessInfo.processInfo.arguments.contains("-demoExportAudio") { settings.kind = .audio }
            if ProcessInfo.processInfo.arguments.contains("-demoExportRun") {
                job.start(project: project, store: store, settings: settings)
            }
        }
        .rtl()
    }

    // MARK: الإعدادات

    private var outSize: CGSize {
        CompositionBuilder.renderSize(ratio: project.aspect.ratio(original: ratio),
                                      shortSide: CGFloat(settings.resolution.rawValue))
    }

    private var hasCaptions: Bool { !project.captionLines.isEmpty }
    private var hasBurned: Bool { project.texts.contains { $0.caption } }

    private var settingsForm: some View {
        VStack(alignment: .leading, spacing: 22) {
            option("ماذا تصدّر؟") {
                Picker("النوع", selection: $settings.kind) {
                    ForEach(ExportSettings.Kind.allCases) { Text($0.title).tag($0) }
                }
            }
            switch settings.kind {
            case .video: videoForm
            case .audio: audioForm
            case .captions: captionsForm
            }
        }
    }

    private var audioForm: some View {
        VStack(alignment: .leading, spacing: 22) {
            option("المحتوى") {
                Picker("المحتوى", selection: $settings.audioMode) {
                    ForEach(ExportSettings.AudioMode.allCases) { Text($0.title).tag($0) }
                }
            }
            infoRow("المدة", formatTime(project.duration))
            failedNote
            exportButton("تصدير الصوت")
            Text("ملف صوت عالي الجودة بكل التعديلات: القص والسرعة ومستوى الصوت والتلاشي. «بدون الموسيقى» يبقي كلام الفيديو والتعليق الصوتي فقط.")
                .font(.caption).foregroundStyle(Theme.text2)
        }
    }

    private var captionsForm: some View {
        VStack(alignment: .leading, spacing: 22) {
            option("الشكل") {
                Picker("الشكل", selection: $settings.captionFormat) {
                    ForEach(ExportSettings.CaptionFormat.allCases) { Text($0.title).tag($0) }
                }
            }
            infoRow("عدد الأسطر", "\(project.captionLines.count)")
            failedNote
            if hasCaptions {
                exportButton("تصدير الترجمة")
            } else {
                Text("لا توجد ترجمة بعد. افتح «الكلام لنص» في المحرر ليكتب كلام الفيديو، ثم ارجع هنا.")
                    .font(.footnote).foregroundStyle(Theme.text2)
            }
            Text("«ملف ترجمة بالتوقيت» يقبله يوتيوب وإنستقرام وبرامج المونتاج. «نص فقط» للنسخ والأرشفة.")
                .font(.caption).foregroundStyle(Theme.text2)
        }
    }

    private func infoRow(_ k: String, _ v: String) -> some View {
        HStack { Text(k); Spacer(); Text(v).ltr() }
            .font(.subheadline).padding(14)
            .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder private var failedNote: some View {
        if case .failed(let e) = job.state { Text("تعذّر التصدير: \(e)").font(.footnote).foregroundStyle(.red) }
    }

    private func exportButton(_ title: String) -> some View {
        Button {
            job.start(project: project, store: store, settings: settings)
        } label: {
            Text(title).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 13)
                .background(Theme.accent, in: RoundedRectangle(cornerRadius: 12))
                .foregroundStyle(.black)
        }
        .buttonStyle(.plain)
    }

    private var videoForm: some View {
        VStack(alignment: .leading, spacing: 22) {
            option("الدقة") {
                Picker("الدقة", selection: $settings.resolution) {
                    ForEach(ExportSettings.Resolution.allCases) { Text($0.title).tag($0) }
                }
            }
            option("الإطارات في الثانية") {
                Picker("الإطارات", selection: $settings.fps) {
                    ForEach(ExportSettings.fpsOptions, id: \.self) { Text("\($0)").tag($0) }
                }
            }
            option("الترميز") {
                Picker("الترميز", selection: $settings.codec) {
                    ForEach(ExportSettings.Codec.allCases) { Text($0.title).tag($0) }
                }
            }

            VStack(spacing: 6) {
                HStack {
                    Text("المقاس النهائي")
                    Spacer()
                    Text(verbatim: "\(Int(outSize.width)) × \(Int(outSize.height))").ltr()
                }
                HStack {
                    Text("المدة")
                    Spacer()
                    Text(formatTime(project.duration)).ltr()
                }
                HStack {
                    Text("الحجم المتوقع")
                    Spacer()
                    Text(sizeText(settings.estimatedMB(duration: project.duration))).fontWeight(.semibold)
                        .foregroundStyle(Theme.accent)
                }
            }
            .font(.subheadline)
            .padding(14)
            .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 12))

            if hasBurned {
                Toggle("اطبع الترجمة على الفيديو", isOn: $settings.burnCaptions)
                    .tint(Theme.accent).font(.subheadline)
            }
            failedNote
            exportButton("تصدير الفيديو")
            Text("«أصغر حجماً» يعطي نفس الجودة تقريباً بنصف الحجم، لكن بعض الأجهزة والبرامج القديمة لا تشغّله.")
                .font(.caption).foregroundStyle(Theme.text2)
        }
    }

    private func option<C: View>(_ title: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.subheadline).foregroundStyle(Theme.text2)
            c().pickerStyle(.segmented).labelsHidden()
        }
    }

    // MARK: التقدم والنتيجة

    private var progressView: some View {
        VStack(spacing: 20) {
            ZStack {
                Circle().stroke(Theme.panel2, lineWidth: 10)
                Circle().trim(from: 0, to: job.progress)
                    .stroke(Theme.accent, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.2), value: job.progress)
                Text("\(Int(job.progress * 100))%").font(.system(size: 30, weight: .bold, design: .rounded))
            }
            .frame(width: 150, height: 150)
            .padding(.top, 30)
            Text("لا تغلق التطبيق حتى ينتهي التصدير").font(.footnote).foregroundStyle(Theme.text2)
            Button("إلغاء", role: .cancel) { job.cancel() }
        }
    }

    private func doneView(_ url: URL) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.circle.fill").font(.system(size: 60)).foregroundStyle(Theme.accent)
                .padding(.top, 20)
            Text("تم التصدير").font(.title3.bold())
            Text(sizeText(fileMB(url))).foregroundStyle(Theme.text2)
            if let n = savedNote { Text(n).font(.footnote).foregroundStyle(Theme.accent) }
            #if os(macOS)
            Button {
                if Platform.saveWithPanel(url) != nil { savedNote = "تم الحفظ" }
            } label: { wide("حفظ في مجلد…", "folder") }
            .buttonStyle(.plain)
            #endif
            if isVideo(url) {
                Button {
                    Task { savedNote = await Platform.saveToPhotos(url) ? "تم الحفظ في الصور" : "تعذر الحفظ في الصور — اسمح للتطبيق بالوصول" }
                } label: { wide("حفظ في الصور", "photo.on.rectangle") }
                .buttonStyle(.plain)
            }
            #if os(iOS)
            Button { showMover = true } label: { wide("حفظ في الملفات", "folder") }
                .buttonStyle(.plain)
                .fileMover(isPresented: $showMover, file: url) { r in
                    if case .success = r { savedNote = "تم الحفظ في الملفات" }
                }
            #endif
            ShareLink(item: url) { wide("مشاركة", "square.and.arrow.up") }
                .buttonStyle(.plain)
            Button("تصدير بإعدادات أخرى") { job.reset(); savedNote = nil }
                .font(.footnote).padding(.top, 6)
        }
        .task {
            #if os(iOS)
            if savedNote == nil, isVideo(url), await Platform.saveToPhotos(url) { savedNote = "حُفظ تلقائياً في الصور" }
            #endif
        }
    }

    private func isVideo(_ url: URL) -> Bool { url.pathExtension.lowercased() == "mp4" }

    private func wide(_ t: String, _ icon: String) -> some View {
        Label(t, systemImage: icon).frame(maxWidth: .infinity).padding(.vertical, 12)
            .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 12))
    }

    private func fileMB(_ url: URL) -> Double {
        let n = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        return Double(n) / 1_048_576
    }
}

func sizeText(_ mb: Double) -> String {
    mb >= 1024 ? String(format: "%.1f غ.ب", mb / 1024) : String(format: "%.0f م.ب", max(1, mb))
}
