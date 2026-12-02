import SwiftUI

/// أدوات الذكاء للمقطع المحدد
struct AISheet: View {
    @ObservedObject var m: EditorModel
    @Environment(\.dismiss) private var dismiss
    @State private var bokeh = 0.0

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: "الذكاء") { dismiss() }
            if let c = m.selectedClip {
                ScrollView {
                    VStack(spacing: 12) {
                        card("waveform.badge.magnifyingglass", "تحسين الصوت",
                             c.audioFile == nil ? "يعزل الكلام عن الضجيج والهواء ويرفع الصوت لمستوى واضح." : "مفعّل ✓ — الصوت المحسّن مستخدم الآن.") {
                            if c.audioFile == nil {
                                action("حسّن الصوت") { m.enhanceClipAudio(); dismiss() }
                            } else {
                                action("ارجع للصوت الأصلي", secondary: true) { m.updateClip(c.id) { $0.audioFile = nil } }
                            }
                        }
                        .opacity(c.isPhoto ? 0.4 : 1).disabled(c.isPhoto)

                        card("person.crop.rectangle", "خلفية سينمائية",
                             "يبقي الأشخاص واضحين ويضبّب ما خلفهم، مثل الوضع السينمائي.") {
                            LabeledSlider(title: "درجة الضبابية", value: $bokeh, range: 0...1,
                                          format: { $0 < 0.01 ? "إيقاف" : "\(Int($0 * 100))%" }) {
                                m.updateClip(c.id) { $0.bokeh = bokeh }
                            }
                        }

                        card("viewfinder", "تتبع الوجه",
                             c.track ? "مفعّل ✓ — الإطار يتبع الوجه تلقائياً." : "عند تحويل فيديو أفقي إلى عمودي، يبقى الوجه في منتصف الإطار ويتبعه.") {
                            if c.track {
                                action("إيقاف التتبع", secondary: true) { m.updateClip(c.id) { $0.track = false } }
                            } else {
                                action(c.trackX.isEmpty ? "حلّل وتتبع الوجه" : "شغّل التتبع") {
                                    if c.trackX.isEmpty { m.trackFace(); dismiss() } else { m.updateClip(c.id) { $0.track = true } }
                                }
                            }
                        }

                        card("sparkles.tv", "رفع الدقة بالذكاء الاصطناعي",
                             upscaleNote(c)) {
                            if c.originalFile != nil {
                                action("ارجع للأصلي", secondary: true) { m.revertUpscale() }
                            } else if VideoEnhancer.isSupported {
                                action("ارفع الدقة") { m.upscaleClip(); dismiss() }
                            }
                        }
                        Text("لتحسين الحدّة وتنقية التشويش بسرعة: «الألوان» ثم شريطَي الحدّة والتنقية.")
                            .font(.caption).foregroundStyle(Theme.text2)
                    }
                    .padding(16)
                }
            }
        }
        .onAppear { bokeh = m.selectedClip?.bokeh ?? 0 }
        .onDisappear { if let c = m.selectedClip, c.bokeh != bokeh { m.updateClip(c.id) { $0.bokeh = bokeh } } }
        .rtl()
    }

    private func upscaleNote(_ c: Clip) -> String {
        if c.originalFile != nil { return "مفعّل ✓ — المقطع بدقة أعلى." }
        if !VideoEnhancer.isSupported { return "يحتاج نظام 26 أو أحدث على جهاز يدعمه." }
        return "يضاعف دقة الفيديو الضعيف ويرجّع التفاصيل. يأخذ وقتاً حسب طول المقطع."
    }

    private func card<C: View>(_ icon: String, _ title: String, _ note: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: icon).foregroundStyle(Theme.accent)
                Text(title).font(.headline)
            }
            Text(note).font(.caption).foregroundStyle(Theme.text2)
            content()
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 12))
    }

    private func action(_ t: String, secondary: Bool = false, _ a: @escaping () -> Void) -> some View {
        Button(action: a) {
            Text(t).font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity).padding(.vertical, 8)
                .background(secondary ? Color.white.opacity(0.08) : Theme.accent, in: RoundedRectangle(cornerRadius: 8))
                .foregroundStyle(secondary ? Color.white : Color.black)
        }
        .buttonStyle(.plain)
    }
}

/// شريط تقدم مهام الذكاء
struct AIProgressOverlay: View {
    @ObservedObject var m: EditorModel
    var body: some View {
        if let t = m.aiTitle {
            ZStack {
                Color.black.opacity(0.6).ignoresSafeArea()
                VStack(spacing: 14) {
                    Image(systemName: "sparkles").font(.system(size: 30)).foregroundStyle(Theme.accent)
                    Text("\(t)…").font(.headline)
                    ProgressView(value: m.aiProgress).tint(Theme.accent).frame(width: 220)
                    Text("\(Int(m.aiProgress * 100))%").font(.caption.monospacedDigit()).foregroundStyle(Theme.text2)
                    Button("إلغاء", role: .cancel) { m.cancelAI() }
                }
                .padding(24)
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: 16))
            }
        }
    }
}
