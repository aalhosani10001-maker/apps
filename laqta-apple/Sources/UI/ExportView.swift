import SwiftUI

struct ExportView: View {
    let project: Project
    @EnvironmentObject var store: ProjectStore
    @Environment(\.dismiss) private var dismiss
    @StateObject private var job = ExportJob()
    @State private var settings = ExportSettings()
    @State private var ratio: CGFloat = 9.0 / 16.0
    @State private var savedNote: String?

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: "تصدير الفيديو") { job.cancel(); dismiss() }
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

    private var settingsForm: some View {
        VStack(alignment: .leading, spacing: 22) {
            option("الدقة") {
                Picker("الدقة", selection: $settings.resolution) {
                    ForEach(ExportSettings.Resolution.allCases) { Text($0.title).tag($0) }
                }
            }
            option("الإطارات في الثانية") {
                Picker("الإطارات", selection: $settings.fps) {
                    ForEach(ExportSettings.fpsOptions, id: \.self) { Text(arabicDigits("\($0)")).tag($0) }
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

            if case .failed(let e) = job.state {
                Text("فشل التصدير: \(e)").font(.footnote).foregroundStyle(.red)
            }

            Button {
                job.start(project: project, store: store, settings: settings)
            } label: {
                Text("تصدير").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 13)
                    .background(Theme.accent, in: RoundedRectangle(cornerRadius: 12))
                    .foregroundStyle(.black)
            }
            .buttonStyle(.plain)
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
                Text("\(Int(job.progress * 100))٪").font(.system(size: 30, weight: .bold, design: .rounded))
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
            Button {
                Task { savedNote = await Platform.saveToPhotos(url) ? "تم الحفظ في الصور" : "تعذر الحفظ في الصور — اسمح للتطبيق بالوصول" }
            } label: { wide("حفظ في الصور", "photo.on.rectangle") }
            .buttonStyle(.plain)
            ShareLink(item: url) { wide("مشاركة", "square.and.arrow.up") }
                .buttonStyle(.plain)
            Button("تصدير بإعدادات أخرى") { job.reset(); savedNote = nil }
                .font(.footnote).padding(.top, 6)
        }
        .task {
            #if os(iOS)
            if savedNote == nil, await Platform.saveToPhotos(url) { savedNote = "حُفظ تلقائياً في الصور" }
            #endif
        }
    }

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

func arabicDigits(_ s: String) -> String {
    let map: [Character: Character] = ["0": "٠", "1": "١", "2": "٢", "3": "٣", "4": "٤",
                                       "5": "٥", "6": "٦", "7": "٧", "8": "٨", "9": "٩"]
    return String(s.map { map[$0] ?? $0 })
}
