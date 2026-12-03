import SwiftUI
import AVFoundation

/// حالة التأليف والمعاينة (خارج الواجهة حتى لا تعيد رسمها بلا داعٍ)
@MainActor
final class MusicMaker: ObservableObject {
    @Published var busy = false
    @Published var progress = 0.0
    @Published var result: URL?
    @Published var playing = false
    @Published var failed = false
    private var player: AVAudioPlayer?
    private var job: Task<Void, Never>?

    func generate(_ req: MusicRequest) {
        stop(); cleanup()
        busy = true; progress = 0; failed = false
        let t0 = Date()
        job = Task {
            let report: @Sendable (Double) -> Void = { [weak self] p in Task { @MainActor in self?.progress = p } }
            do {
                let url = try await Task.detached(priority: .userInitiated) { try MusicComposer.compose(req, progress: report) }.value
                Diag.shared.log("تأليف موسيقى \(req.mood.rawValue) مدة \(Int(req.duration)) في \(String(format: "%.1f", Date().timeIntervalSince(t0))) ث")
                if Task.isCancelled { try? FileManager.default.removeItem(at: url); return }
                result = url
                busy = false
                toggle()
            } catch {
                Diag.shared.log("فشل التأليف: \(error.localizedDescription)")
                failed = true; busy = false
            }
        }
    }

    func toggle() {
        guard let url = result else { return }
        if playing { player?.pause(); playing = false; return }
        if player == nil || player?.url != url { player = try? AVAudioPlayer(contentsOf: url) }
        playing = player?.play() ?? false
    }

    func stop() { player?.stop(); player = nil; playing = false }

    /// يحذف المعاينة إن لم تُضف
    func cleanup() {
        if let u = result { try? FileManager.default.removeItem(at: u) }
        result = nil
    }

    func cancel() { job?.cancel(); job = nil; busy = false; stop(); cleanup() }
}

/// «مؤلف لقطة»: موسيقى مجانية بطول الفيديو من وصف قصير
struct MusicSheet: View {
    @ObservedObject var m: EditorModel
    @Environment(\.dismiss) private var dismiss
    @StateObject private var maker = MusicMaker()
    @State private var prompt = ""
    @State private var mood = MusicMood.inspiring
    @State private var energy = 0.5
    @State private var seed = UInt64.random(in: 1...UInt64(UInt32.max))
    @State private var adding = false

    private var duration: Double { min(MusicComposer.maxDuration, max(6, m.project.duration)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SheetHeader(title: "مؤلف لقطة") { maker.cancel(); dismiss() }
            Text("اكتب وصفاً أو اختر نوعاً، ويؤلف لك موسيقى جديدة بطول الفيديو كاملاً (\(formatTime(duration))). مجانية وتُصنع على جهازك.")
                .font(.footnote).foregroundStyle(Theme.text2)
                .fixedSize(horizontal: false, vertical: true)

            TextField("مثال: موسيقى ملهمة لفيديو إنساني", text: $prompt)
                .textFieldStyle(.roundedBorder)
                .onChange(of: prompt) { t in
                    if let d = MusicMood.detect(t) { mood = d }
                    if let e = MusicMood.energyHint(t) { energy = e }
                }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(MusicMood.allCases) { md in
                        Button { mood = md } label: {
                            Label(md.title, systemImage: md.icon)
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 12).padding(.vertical, 8)
                                .background(Capsule().fill(mood == md ? Theme.accent : Theme.panel2))
                                .foregroundStyle(mood == md ? Color.black : Color.white)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            HStack(spacing: 10) {
                Text("هادئة").font(.caption).foregroundStyle(Theme.text2)
                Slider(value: $energy, in: 0...1).tint(Theme.accent)
                Text("قوية").font(.caption).foregroundStyle(Theme.text2)
            }

            if maker.busy {
                VStack(alignment: .leading, spacing: 6) {
                    ProgressView(value: maker.progress).tint(Theme.accent)
                    Text("جارٍ التأليف… \(Int(maker.progress * 100))%").font(.caption).foregroundStyle(Theme.text2)
                }
            } else if maker.result != nil {
                HStack(spacing: 10) {
                    Button { maker.toggle() } label: {
                        Image(systemName: maker.playing ? "pause.fill" : "play.fill").frame(width: 44, height: 36)
                    }
                    .buttonStyle(.bordered)
                    Button { newVersion() } label: { Label("نسخة أخرى", systemImage: "arrow.triangle.2.circlepath") }
                        .buttonStyle(.bordered)
                    Spacer()
                    Button { add() } label: { Text("أضف للفيديو").bold() }
                        .buttonStyle(.borderedProminent).tint(Theme.accent).foregroundStyle(.black)
                        .disabled(adding)
                }
            } else {
                Button { generate() } label: {
                    Label("ألّف الموسيقى", systemImage: "wand.and.stars").bold().frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent).tint(Theme.accent).foregroundStyle(.black)
            }
            if maker.failed { Text("تعذّر التأليف، جرّب مرة أخرى").font(.caption).foregroundStyle(.red) }
            Spacer(minLength: 0)
        }
        .padding(20)
        .environment(\.layoutDirection, .rightToLeft)
        .onChange(of: mood) { _ in if maker.result != nil { maker.stop(); maker.cleanup() } }
        .onDisappear { maker.cancel() }
        .onAppear {
            if ProcessInfo.processInfo.arguments.contains("-demoMusicRun") { generate() }
        }
    }

    private func generate() {
        maker.generate(MusicRequest(mood: mood, energy: energy, duration: duration, seed: seed))
    }

    private func newVersion() {
        seed = UInt64.random(in: 1...UInt64(UInt32.max))
        generate()
    }

    private func add() {
        guard let url = maker.result else { return }
        maker.stop()
        adding = true
        let title = "موسيقى \(mood.title)"
        Task {
            if var a = try? await m.store.addAudio(projectID: m.project.id, from: url, name: title) {
                a.volume = 0.8
                maker.result = nil
                m.addVoice(a, at: 0)
                dismiss()
            }
            adding = false
        }
    }
}

/// للتجربة على المحاكي: يؤلف عينة من كل نوع ويحفظها في المستندات مع زمن التأليف
enum MusicDemo {
    static func renderAll() {
        Task.detached(priority: .userInitiated) {
            let fm = FileManager.default
            let docs = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
            var report = ""
            for md in MusicMood.allCases {
                let dur = md == .inspiring ? 180.0 : 45.0
                let t0 = Date()
                do {
                    let u = try MusicComposer.compose(MusicRequest(mood: md, energy: 0.6, duration: dur, seed: 42)) { _ in }
                    let dst = docs.appendingPathComponent("music-\(md.rawValue).m4a")
                    try? fm.removeItem(at: dst)
                    try fm.moveItem(at: u, to: dst)
                    report += "\(md.rawValue) \(Int(dur))s in \(String(format: "%.2f", Date().timeIntervalSince(t0)))s\n"
                } catch {
                    report += "\(md.rawValue) FAILED \(error)\n"
                }
            }
            try? report.write(to: docs.appendingPathComponent("music-done.txt"), atomically: true, encoding: .utf8)
        }
    }
}
