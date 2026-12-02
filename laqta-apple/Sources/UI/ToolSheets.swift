import SwiftUI

/// رأس موحّد للنوافذ السفلية
struct SheetHeader: View {
    let title: String
    let done: () -> Void
    var body: some View {
        HStack {
            Text(title).font(.headline)
            Spacer()
            Button("تم", action: done).fontWeight(.semibold).foregroundStyle(Theme.accent)
        }
        .padding(.horizontal, 18).padding(.top, 16)
    }
}

struct SpeedSheet: View {
    @ObservedObject var m: EditorModel
    @Environment(\.dismiss) private var dismiss
    private let presets: [Double] = [0.25, 0.5, 0.75, 1, 1.5, 2, 3, 4]
    @State private var value: Double = 1

    var body: some View {
        VStack(spacing: 18) {
            SheetHeader(title: "السرعة") { dismiss() }
            Text(String(format: "×%g", value)).font(.system(size: 30, weight: .bold, design: .rounded))
            Slider(value: $value, in: 0.25...4, step: 0.05) { editing in
                if !editing { apply() }
            }
            .padding(.horizontal, 24)
            .ltr()
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 10) {
                ForEach(presets, id: \.self) { p in
                    Button {
                        value = p
                        apply()
                    } label: {
                        Text(String(format: "×%g", p))
                            .frame(maxWidth: .infinity).padding(.vertical, 9)
                            .background(abs(value - p) < 0.01 ? Theme.accent.opacity(0.25) : Theme.panel2,
                                        in: RoundedRectangle(cornerRadius: 8))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 18)
            Text("المدة الجديدة: \(formatSeconds(newDuration))").font(.footnote).foregroundStyle(Theme.text2)
            Spacer(minLength: 0)
        }
        .onAppear { value = m.selectedClip?.speed ?? 1 }
        .onDisappear { apply() }
        .rtl()
    }

    private var newDuration: Double {
        guard let c = m.selectedClip else { return 0 }
        return (c.end - c.start) / value
    }

    private func apply() {
        let v = (value * 100).rounded() / 100
        m.updateSelected { $0.speed = v }
    }
}

struct VolumeSheet: View {
    @ObservedObject var m: EditorModel
    @Environment(\.dismiss) private var dismiss
    @State private var value: Double = 1

    var body: some View {
        VStack(spacing: 18) {
            SheetHeader(title: "الصوت") { dismiss() }
            Text("\(Int(value * 100))%").font(.system(size: 30, weight: .bold, design: .rounded))
            HStack {
                Image(systemName: "speaker.fill")
                Slider(value: $value, in: 0...1, step: 0.05) { editing in
                    if !editing { m.updateSelected { $0.volume = Float(value) } }
                }
                Image(systemName: "speaker.wave.3.fill")
            }
            .padding(.horizontal, 24)
            .ltr()
            Button {
                value = value == 0 ? 1 : 0
                m.updateSelected { $0.volume = Float(value) }
            } label: {
                Label(value == 0 ? "إلغاء الكتم" : "كتم الصوت",
                      systemImage: value == 0 ? "speaker.wave.2.fill" : "speaker.slash.fill")
                    .padding(.horizontal, 18).padding(.vertical, 10)
                    .background(Theme.panel2, in: Capsule())
            }
            .buttonStyle(.plain)
            Spacer(minLength: 0)
        }
        .onAppear { value = Double(m.selectedClip?.volume ?? 1) }
        .onDisappear { m.updateSelected { $0.volume = Float(value) } }
        .rtl()
    }
}

struct AspectSheet: View {
    @ObservedObject var m: EditorModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 16) {
            SheetHeader(title: "مقاس الفيديو") { dismiss() }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(AspectRatio.allCases) { a in
                        Button { m.setAspect(a) } label: {
                            VStack(spacing: 8) {
                                Image(systemName: a.icon).font(.system(size: 26))
                                Text(a.title).font(.caption)
                            }
                            .frame(width: 92, height: 82)
                            .background(m.project.aspect == a ? Theme.accent.opacity(0.25) : Theme.panel2,
                                        in: RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10)
                                .stroke(m.project.aspect == a ? Theme.accent : .clear, lineWidth: 1.5))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 18)
            }
            VStack(alignment: .leading, spacing: 10) {
                Text("خلفية الفراغات").font(.subheadline)
                Picker("الخلفية", selection: Binding(get: { m.project.background }, set: { m.setBackground($0, nil) })) {
                    ForEach(BackgroundKind.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                if m.project.background == .color {
                    HStack(spacing: 8) {
                        ForEach(["1C1C1E", "FFFFFF", "22D6CC", "0A84FF", "FF453A", "FFD60A", "30D158", "BF5AF2"], id: \.self) { h in
                            Circle().fill(Color(hex: h)).frame(width: 26, height: 26)
                                .overlay(Circle().stroke(m.project.backgroundHex == h ? Theme.accent : .white.opacity(0.3),
                                                         lineWidth: m.project.backgroundHex == h ? 3 : 1))
                                .onTapGesture { m.setBackground(.color, h) }
                        }
                    }
                }
                Text("«ضبابية» تملأ الفراغ بنسخة مكبّرة ضبابية من نفس المقطع.")
                    .font(.caption).foregroundStyle(Theme.text2)
            }
            .padding(.horizontal, 18)
            Spacer(minLength: 0)
        }
        .rtl()
    }
}
