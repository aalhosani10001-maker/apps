import SwiftUI

// MARK: تعديل الإطار (تدوير، قلب، تقريب، تحريك)

struct TransformSheet: View {
    @ObservedObject var m: EditorModel
    @Environment(\.dismiss) private var dismiss
    @State private var c: Clip?

    var body: some View {
        VStack(spacing: 14) {
            SheetHeader(title: "تعديل الإطار") { dismiss() }
            if c != nil {
                HStack(spacing: 12) {
                    big("rotate.right", "تدوير") { c?.rotation += 1; commit() }
                    big("arrow.left.and.right.righttriangle.left.righttriangle.right", "قلب") { c?.flip.toggle(); commit() }
                    big(c?.kenBurns == true ? "sparkles" : "sparkle", c?.kenBurns == true ? "إيقاف الحركة" : "حركة تقريب") {
                        c?.kenBurns.toggle(); commit()
                    }
                }
                VStack(spacing: 10) {
                    LabeledSlider(title: "التقريب", value: bind(\.zoom), range: 0.5...3,
                                  format: { String(format: "×%.1f", $0) }, onCommit: commit)
                    LabeledSlider(title: "يمين ويسار", value: bind(\.offsetX), onCommit: commit)
                    LabeledSlider(title: "أعلى وأسفل", value: bind(\.offsetY), onCommit: commit)
                    Button("إعادة الضبط") {
                        c?.rotation = 0; c?.flip = false; c?.zoom = 1; c?.offsetX = 0; c?.offsetY = 0; c?.kenBurns = false
                        commit()
                    }
                    .font(.footnote)
                }
                .padding(.horizontal, 18)
            }
            Spacer(minLength: 0)
        }
        .onAppear { c = m.selectedClip }
        .onDisappear { commit() }
        .rtl()
    }

    private func big(_ icon: String, _ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 22))
                Text(title).font(.caption)
            }
            .frame(width: 96, height: 70)
            .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }

    private func bind(_ kp: WritableKeyPath<Clip, Double>) -> Binding<Double> {
        Binding(get: { c?[keyPath: kp] ?? 0 }, set: { c?[keyPath: kp] = $0 })
    }

    private func commit() {
        guard let c else { return }
        m.updateSelected { $0 = c }
    }
}

// MARK: الملصق (شعار أو صورة)

struct StickerSheet: View {
    @ObservedObject var m: EditorModel
    let id: UUID
    @Environment(\.dismiss) private var dismiss
    @State private var s: StickerItem?

    var body: some View {
        VStack(spacing: 14) {
            SheetHeader(title: "الملصق") { dismiss() }
            if s != nil {
                VStack(spacing: 12) {
                    LabeledSlider(title: "الحجم", value: bind(\.width), range: 0.05...1,
                                  format: { "\(Int($0 * 100))%" }, onCommit: commit)
                    LabeledSlider(title: "الشفافية", value: bind(\.opacity), range: 0.1...1,
                                  format: { "\(Int($0 * 100))%" }, onCommit: commit)
                    Picker("الحركة", selection: Binding(get: { s?.anim ?? .fade }, set: { s?.anim = $0; commit() })) {
                        ForEach(OverlayAnim.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    HStack {
                        Button("طوال الفيديو") { s?.start = 0; s?.duration = max(0.5, m.project.duration); commit() }
                        Spacer()
                        Button("حذف", role: .destructive) { m.deleteSelectedSticker(); dismiss() }
                    }
                    .font(.footnote)
                    Text("اسحب الملصق فوق المعاينة لتغيير مكانه، واسحب شريطه البرتقالي لتغيير وقته.")
                        .font(.caption).foregroundStyle(Theme.text2)
                }
                .padding(.horizontal, 18)
            }
            Spacer(minLength: 0)
        }
        .onAppear { s = m.project.stickers.first { $0.id == id } }
        .onDisappear { commit() }
        .rtl()
    }

    private func bind(_ kp: WritableKeyPath<StickerItem, Double>) -> Binding<Double> {
        Binding(get: { s?[keyPath: kp] ?? 0 }, set: { s?[keyPath: kp] = $0 })
    }

    private func commit() {
        guard let s else { return }
        m.updateSticker(id) { $0 = s }
    }
}

// MARK: التعليق الصوتي

struct VoiceSheet: View {
    @ObservedObject var m: EditorModel
    @Environment(\.dismiss) private var dismiss
    @StateObject private var rec = VoiceRecorder()
    @State private var startAt = 0.0
    @State private var failed = false

    var body: some View {
        VStack(spacing: 18) {
            SheetHeader(title: "تعليق صوتي") { finish(); dismiss() }
            Text(rec.recording ? "جارٍ التسجيل… \(formatTime(rec.elapsed, fraction: true))"
                 : "يبدأ التسجيل من مكان المؤشر \(formatTime(m.currentTime))")
                .font(.subheadline).foregroundStyle(rec.recording ? .red : Theme.text2)
            Capsule().fill(Color.red.opacity(0.8))
                .frame(width: max(8, CGFloat(rec.level) * 220), height: 6)
                .animation(.linear(duration: 0.1), value: rec.level)
            Button {
                if rec.recording { finish() } else { begin() }
            } label: {
                ZStack {
                    Circle().stroke(Color.white, lineWidth: 4).frame(width: 78, height: 78)
                    if rec.recording {
                        RoundedRectangle(cornerRadius: 6).fill(Color.red).frame(width: 30, height: 30)
                    } else {
                        Circle().fill(Color.red).frame(width: 62, height: 62)
                    }
                }
            }
            .buttonStyle(.plain)
            if failed {
                Text("لا يمكن الوصول إلى الميكروفون. اسمح للتطبيق من الإعدادات.").font(.footnote).foregroundStyle(.red)
            }
            Text("يُكتم صوت الفيديو أثناء التسجيل حتى لا يدخل في الميكروفون.").font(.caption).foregroundStyle(Theme.text2)
            Spacer(minLength: 0)
        }
        .rtl()
    }

    private func begin() {
        startAt = m.currentTime
        Task {
            guard await rec.start() else { failed = true; return }
            m.player.isMuted = true
            if !m.isPlaying { m.togglePlay() }
        }
    }

    private func finish() {
        guard rec.recording else { return }
        let url = rec.stop()
        m.pause()
        m.player.isMuted = false
        guard let url else { return }
        Task {
            if let a = try? await m.store.addAudio(projectID: m.project.id, from: url, name: "تعليق صوتي") {
                m.addVoice(a, at: startAt)
            }
        }
    }
}

/// إعدادات الطبقة فوق المشهد: الحجم والشفافية والصوت والموضع
struct LayerSheet: View {
    @ObservedObject var m: EditorModel
    let id: UUID
    @Environment(\.dismiss) private var dismiss
    @State private var l: LayerClip?

    var body: some View {
        VStack(spacing: 14) {
            SheetHeader(title: "الطبقة") { dismiss() }
            if let cur = l {
                VStack(spacing: 12) {
                    LabeledSlider(title: "الحجم", value: bind(\.scale), range: 0.1...1,
                                  format: { "\(Int($0 * 100))%" }, onCommit: commit)
                    LabeledSlider(title: "الشفافية", value: bind(\.opacity), range: 0.1...1,
                                  format: { "\(Int($0 * 100))%" }, onCommit: commit)
                    if !cur.isPhoto {
                        LabeledSlider(title: "الصوت", value: Binding(get: { Double(l?.volume ?? 1) }, set: { l?.volume = Float($0) }),
                                      range: 0...1, format: { "\(Int($0 * 100))%" }, onCommit: commit)
                    }
                    HStack(spacing: 8) {
                        place("أعلى", 0.5, 0.25)
                        place("الوسط", 0.5, 0.5)
                        place("أسفل", 0.5, 0.75)
                        place("زاوية", 0.75, 0.2)
                    }
                    .font(.footnote)
                    Text("اسحب الطبقة فوق المعاينة لتغيير مكانها، واسحب شريطها الأزرق لتغيير وقتها أو قصها.")
                        .font(.caption).foregroundStyle(Theme.text2)
                }
                .padding(.horizontal, 18)
            }
            Spacer(minLength: 0)
        }
        .onAppear { l = m.project.layers.first { $0.id == id } }
        .onDisappear { commit() }
        .rtl()
    }

    private func place(_ title: String, _ x: Double, _ y: Double) -> some View {
        Button(title) { l?.x = x; l?.y = y; commit() }
            .buttonStyle(.bordered).frame(maxWidth: .infinity)
    }

    private func bind(_ kp: WritableKeyPath<LayerClip, Double>) -> Binding<Double> {
        Binding(get: { l?[keyPath: kp] ?? 0 }, set: { l?[keyPath: kp] = $0 })
    }

    private func commit() {
        guard let v = l else { return }
        m.updateLayer(id) { $0 = v }
    }
}
