import SwiftUI
import CoreImage
import AVFoundation

/// شريط تمرير بعنوان وقيمة، يطبّق عند رفع الإصبع
struct LabeledSlider: View {
    let title: String
    @Binding var value: Double
    var range: ClosedRange<Double> = -1...1
    var format: (Double) -> String = { String(format: "%+.0f", $0 * 100) }
    var onCommit: () -> Void = {}

    var body: some View {
        VStack(spacing: 2) {
            HStack {
                Text(title).font(.footnote)
                Spacer()
                Text(format(value)).font(.caption.monospacedDigit()).foregroundStyle(Theme.text2)
            }
            Slider(value: $value, in: range) { editing in if !editing { onCommit() } }
        }
    }
}

// MARK: الألوان والفلاتر

struct ColorSheet: View {
    @ObservedObject var m: EditorModel
    @Environment(\.dismiss) private var dismiss
    @State private var c = ColorAdjust()
    @State private var previews: [String: CGImage] = [:]
    @State private var live: CGImage?
    @State private var base: CIImage?
    private static let ctx = CIContext()

    var body: some View {
        VStack(spacing: 12) {
            SheetHeader(title: "الألوان والفلاتر") { dismiss() }
            if let live {
                Image(decorative: live, scale: 1).resizable().scaledToFit()
                    .frame(height: 150).clipShape(RoundedRectangle(cornerRadius: 8))
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(ColorFilter.all) { f in
                        Button {
                            c.filter = f.id
                            commit()
                        } label: {
                            VStack(spacing: 4) {
                                ZStack {
                                    Theme.panel2
                                    if let p = previews[f.id] { Image(decorative: p, scale: 1).resizable().scaledToFill() }
                                }
                                .frame(width: 62, height: 62)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                .overlay(RoundedRectangle(cornerRadius: 8)
                                    .stroke(c.filter == f.id ? Theme.accent : .clear, lineWidth: 2))
                                Text(f.title).font(.system(size: 10))
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 18)
            }
            ScrollView {
                VStack(spacing: 10) {
                    if !c.filter.isEmpty {
                        LabeledSlider(title: "قوة الفلتر", value: $c.intensity, range: 0...1,
                                      format: { "\(Int($0 * 100))%" }, onCommit: commit)
                    }
                    LabeledSlider(title: "السطوع", value: $c.brightness, onCommit: commit)
                    LabeledSlider(title: "التباين", value: $c.contrast, onCommit: commit)
                    LabeledSlider(title: "التشبع", value: $c.saturation, onCommit: commit)
                    LabeledSlider(title: "الدفء", value: $c.warmth, onCommit: commit)
                    LabeledSlider(title: "الحدّة", value: $c.sharpen, range: 0...1,
                                  format: { "\(Int($0 * 100))%" }, onCommit: commit)
                    LabeledSlider(title: "تنقية التشويش", value: $c.denoise, range: 0...1,
                                  format: { "\(Int($0 * 100))%" }, onCommit: commit)
                    LabeledSlider(title: "تظليل الأطراف", value: $c.vignette, range: 0...1,
                                  format: { "\(Int($0 * 100))%" }, onCommit: commit)
                    HStack {
                        Button("إعادة الضبط") { c = ColorAdjust(); commit() }
                        Spacer()
                        Button("تطبيق على كل المقاطع") { m.applyColorToAll(c) }.fontWeight(.semibold)
                    }
                    .font(.footnote)
                    .padding(.top, 4)
                }
                .padding(.horizontal, 18)
            }
        }
        .onAppear { c = m.selectedClip?.color ?? ColorAdjust() }
        .task { await loadBase() }
        .onChange(of: c) { _ in updateLive() }
        .onDisappear { commit() }
        .rtl()
    }

    private func commit() { m.updateSelected { $0.color = c } }

    /// إطار خام من المقطع نفسه (بدون ألوانه الحالية) لمعاينة التعديل مباشرة
    private func loadBase() async {
        guard let clip = m.selectedClip else { return }
        let g = AVAssetImageGenerator(asset: AVURLAsset(url: m.mediaURL(clip.fileName)))
        g.appliesPreferredTrackTransform = true
        g.maximumSize = CGSize(width: 480, height: 480)
        let local = m.project.locate(m.currentTime).map { $0.local } ?? 0
        let t = min(clip.end - 0.05, clip.start + local * clip.speed)
        guard let img = try? await g.image(at: CMTime(seconds: max(0, t), preferredTimescale: 600)).image else { return }
        base = CIImage(cgImage: img)
        makePreviews()
        updateLive()
    }

    private func updateLive() {
        guard let b = base else { return }
        let out = Effects.color(b, c).cropped(to: b.extent)
        live = Self.ctx.createCGImage(out, from: b.extent)
    }

    private func makePreviews() {
        guard let b = base else { return }
        let small = b.transformed(by: CGAffineTransform(scaleX: 0.3, y: 0.3))
        var out: [String: CGImage] = [:]
        for f in ColorFilter.all {
            var adj = ColorAdjust()
            adj.filter = f.id
            if let cg = Self.ctx.createCGImage(Effects.color(small, adj).cropped(to: small.extent), from: small.extent) {
                out[f.id] = cg
            }
        }
        previews = out
    }
}

// MARK: الانتقالات

struct TransitionSheet: View {
    @ObservedObject var m: EditorModel
    let index: Int
    @Environment(\.dismiss) private var dismiss
    @State private var t = Transition()

    var body: some View {
        VStack(spacing: 14) {
            SheetHeader(title: "الانتقال بين المقطعين") { dismiss() }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 10) {
                ForEach(TransitionKind.allCases) { k in
                    Button {
                        t.kind = k
                        m.setTransition(at: index, t)
                    } label: {
                        VStack(spacing: 5) {
                            Image(systemName: k.icon).font(.system(size: 18))
                                .frame(width: 48, height: 40)
                                .background(t.kind == k ? Theme.accent.opacity(0.3) : Theme.panel2,
                                            in: RoundedRectangle(cornerRadius: 8))
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(t.kind == k ? Theme.accent : .clear, lineWidth: 1.5))
                            Text(k.title).font(.system(size: 9)).lineLimit(1).minimumScaleFactor(0.7)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
            if t.kind != .none {
                LabeledSlider(title: "المدة", value: $t.duration, range: 0.2...1.5,
                              format: { String(format: "%.1fث", $0) }) { m.setTransition(at: index, t) }
                    .padding(.horizontal, 18)
            }
            Button("تطبيق على كل المقاطع") { m.applyTransitionToAll(t) }
                .font(.footnote.weight(.semibold))
            Spacer(minLength: 0)
        }
        .onAppear { if index < m.project.clips.count { t = m.project.clips[index].transition } }
        .rtl()
    }
}

// MARK: النص

struct TextSheet: View {
    @ObservedObject var m: EditorModel
    let id: UUID
    @Environment(\.dismiss) private var dismiss
    @State private var t = TextItem()
    @State private var loaded = false
    private let colors = ["FFFFFF", "000000", "FFD60A", "FF453A", "30D158", "22D6CC", "0A84FF", "BF5AF2", "FF9F0A"]

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: "النص") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    TextField("اكتب النص", text: $t.text, axis: .vertical)
                        .lineLimit(1...4)
                        .padding(10)
                        .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 10))
                    HStack(spacing: 8) {
                        ForEach(colors, id: \.self) { h in
                            Circle().fill(Color(hex: h)).frame(width: 28, height: 28)
                                .overlay(Circle().stroke(t.colorHex == h ? Theme.accent : Color.white.opacity(0.3),
                                                         lineWidth: t.colorHex == h ? 3 : 1))
                                .onTapGesture { t.colorHex = h }
                        }
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(FontChoice.all) { f in
                                Text(f.id.isEmpty ? "النظام" : "لقطة")
                                    .font(f.regular.isEmpty ? .system(size: 17, weight: .bold) : .custom(f.bold, fixedSize: 17))
                                    .frame(width: 70, height: 44)
                                    .background(t.font == f.id ? Theme.accent.opacity(0.3) : Theme.panel2,
                                                in: RoundedRectangle(cornerRadius: 8))
                                    .overlay(alignment: .bottom) {
                                        Text(f.title).font(.system(size: 8)).foregroundStyle(Theme.text2).offset(y: 12)
                                    }
                                    .onTapGesture { t.font = f.id }
                            }
                        }
                        .padding(.bottom, 12)
                    }
                    Picker("الشكل", selection: $t.style) {
                        ForEach(TextStyleKind.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    LabeledSlider(title: "الحجم", value: $t.size, range: 0.03...0.16, format: { "\(Int($0 * 1000))" })
                    HStack {
                        Text("المكان").font(.footnote)
                        Spacer()
                        ForEach([("أعلى", 0.15), ("وسط", 0.5), ("أسفل", 0.82)], id: \.0) { item in
                            Button(item.0) { t.y = item.1; t.x = 0.5 }
                                .font(.footnote).buttonStyle(.bordered)
                        }
                    }
                    Text("ويمكنك سحب النص بإصبعك فوق المعاينة.").font(.caption).foregroundStyle(Theme.text2)
                    LabeledSlider(title: "المدة", value: $t.duration, range: 0.5...max(0.6, m.project.duration - t.start),
                                  format: { String(format: "%.1fث", $0) })
                    Toggle("عريض", isOn: $t.bold).font(.footnote)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("حركة الظهور").font(.footnote)
                        Picker("الحركة", selection: $t.anim) {
                            ForEach(OverlayAnim.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }
                    HStack {
                        Button("يبدأ عند المؤشر") {
                            t.start = min(m.currentTime, max(0, m.project.duration - 0.5))
                            t.duration = min(t.duration, max(0.5, m.project.duration - t.start))
                        }
                        Spacer()
                        Button("تكرار") { m.duplicateSelectedText(); dismiss() }
                        Button("حذف", role: .destructive) { m.deleteSelectedText(); dismiss() }
                    }
                    .font(.footnote)
                }
                .padding(18)
            }
        }
        .onAppear {
            if let x = m.project.texts.first(where: { $0.id == id }) { t = x }
            loaded = true
        }
        // تطبيق بعد توقف الكتابة قليلاً
        .task(id: t) {
            guard loaded else { return }
            try? await Task.sleep(nanoseconds: 450_000_000)
            if !Task.isCancelled { m.updateText(id) { $0 = t } }
        }
        // لا يضيع آخر تعديل إذا أُغلقت النافذة قبل انتهاء الانتظار
        .onDisappear { if loaded { m.updateText(id) { $0 = t } } }
        .rtl()
    }
}

// MARK: الموسيقى

struct AudioSheet: View {
    @ObservedObject var m: EditorModel
    let id: UUID
    @Environment(\.dismiss) private var dismiss
    @State private var a: AudioItem?

    var body: some View {
        VStack(spacing: 14) {
            SheetHeader(title: a?.name ?? "الصوت") { dismiss() }
            if a != nil {
                VStack(spacing: 12) {
                    LabeledSlider(title: "مستوى الصوت", value: binding(\.volumeD), range: 0...1,
                                  format: { "\(Int($0 * 100))%" }, onCommit: commit)
                    LabeledSlider(title: "ظهور تدريجي", value: binding(\.fadeIn), range: 0...5,
                                  format: { String(format: "%.1fث", $0) }, onCommit: commit)
                    LabeledSlider(title: "اختفاء تدريجي", value: binding(\.fadeOut), range: 0...5,
                                  format: { String(format: "%.1fث", $0) }, onCommit: commit)
                    HStack {
                        Button("تقسيم عند المؤشر") { m.splitSelectedAudio(); dismiss() }
                        Spacer()
                        Button("حذف", role: .destructive) { m.deleteSelectedAudio(); dismiss() }
                    }
                    .font(.footnote)
                    Text("اسحب الشريط الأخضر لتحريك الصوت، واسحب طرفيه لقصّه.")
                        .font(.caption).foregroundStyle(Theme.text2)
                }
                .padding(.horizontal, 18)
            }
            Spacer(minLength: 0)
        }
        .onAppear { a = m.project.audios.first { $0.id == id } }
        .onDisappear { commit() }
        .rtl()
    }

    private func binding(_ kp: WritableKeyPath<AudioItem, Double>) -> Binding<Double> {
        Binding(get: { a?[keyPath: kp] ?? 0 }, set: { a?[keyPath: kp] = $0 })
    }

    private func commit() {
        guard let a else { return }
        m.updateAudio(id) { $0 = a }
    }
}

extension AudioItem {
    var volumeD: Double {
        get { Double(volume) }
        set { volume = Float(newValue) }
    }
}
