import SwiftUI
import CoreText

@main
struct LaqtaApp: App {
    @StateObject private var store = ProjectStore()

    init() {
        Diag.shared.installCrashHandlers()
        VoiceRecorder.prepareSession()
        // تسجيل الخطوط العربية المضمّنة
        for u in Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? [] {
            CTFontManagerRegisterFontsForURL(u as CFURL, .process, nil)
        }
        Diag.shared.log("تشغيل \(Diag.shared.appVersion)")
    }

    #if os(macOS)
    var body: some Scene {
        WindowGroup {
            RootView().environmentObject(store)
        }
        .defaultSize(width: 1180, height: 820)
    }
    #else
    var body: some Scene {
        WindowGroup {
            RootView().environmentObject(store)
        }
    }
    #endif
}

struct RootView: View {
    @EnvironmentObject var store: ProjectStore
    @State private var path: [UUID] = []
    @State private var crashNotice = false

    var body: some View {
        NavigationStack(path: $path) {
            HomeView(path: $path)
                .navigationDestination(for: UUID.self) { id in
                    if let p = store.project(id) {
                        EditorView(project: p, store: store) { if !path.isEmpty { path.removeLast() } }
                    } else {
                        Text("المشروع غير موجود").foregroundStyle(Theme.text2)
                    }
                }
        }
        .rtl()
        .preferredColorScheme(.dark)
        .tint(Theme.accent)
        .alert("توقف التطبيق في المرة السابقة", isPresented: $crashNotice) {
            Button("نسخ التقرير") { Platform.copy(Diag.shared.report()) }
            Button("تجاهل", role: .cancel) {}
        } message: {
            Text("يمكنك نسخ التقرير وإرساله لإصلاح المشكلة.")
        }
        .task {
            if Diag.shared.crashedLastRun { crashNotice = true }
            if ProcessInfo.processInfo.arguments.contains("-demo") { crashNotice = false }
            await demoSetup()
        }
    }

    /// للقطات المحاكي فقط: مشروع تجريبي من ملف
    private func demoSetup() async {
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-demoEmpty") {
            for p in store.projects { store.delete(p.id) }
            return
        }
        guard let i = args.firstIndex(of: "-demo"), i + 1 < args.count else { return }
        for p in store.projects { store.delete(p.id) }
        let src = URL(fileURLWithPath: args[i + 1])
        var p = store.create(name: "مشروع تجريبي")
        var clips: [Clip] = []
        for _ in 0..<3 {
            do { clips.append(try await store.addMedia(projectID: p.id, from: src)) }
            catch { Diag.shared.log("تجربة: فشل الاستيراد \(error)") }
        }
        if clips.count > 1 { clips[1].speed = 2 }
        if let j = args.firstIndex(of: "-demoPhoto"), j + 1 < args.count {
            do { clips.append(try await store.addPhoto(projectID: p.id, from: URL(fileURLWithPath: args[j + 1]))) }
            catch { Diag.shared.log("تجربة: فشل الصورة \(error)") }
        }
        if clips.count > 2 {
            clips[0].transition.kind = .fade
            clips[0].transition.duration = 0.8
            clips[1].transition.kind = .slideLeft
            clips[1].color.warmth = 0.8
            clips[1].color.filter = "CIPhotoEffectChrome"
        }
        var text = TextItem()
        text.text = "مرحباً بكم في لقطة"
        text.start = 0.3
        text.duration = 4
        text.style = .box
        text.font = "almarai"
        text.anim = .slideUp
        p.texts = [text]
        p.background = .blur
        if clips.count > 0 { clips[0].zoom = 0.7; clips[0].kenBurns = true; clips[0].color.sharpen = 0.5 }
        if clips.count > 1 { clips[1].bokeh = 0.8 }
        if let j = args.firstIndex(of: "-demoPhoto"), j + 1 < args.count,
           let st = try? store.addSticker(projectID: p.id, from: URL(fileURLWithPath: args[j + 1])) {
            var s = st
            s.duration = 11
            p.stickers = [s]
        }
        if let a = try? await store.addAudio(projectID: p.id, from: src, name: "موسيقى تجريبية") { p.audios = [a] }
        if let j = args.firstIndex(of: "-demoVoice"), j + 1 < args.count,
           var v = try? await store.addAudio(projectID: p.id, from: URL(fileURLWithPath: args[j + 1]), name: "تعليق صوتي") {
            v.start = 0.5
            p.audios.append(v)
        }
        p.clips = clips
        if args.contains("-demoLayer"), let c = clips.first(where: { !$0.isPhoto }) {
            var l = LayerClip(fileName: c.fileName, isPhoto: false, sourceDuration: c.sourceDuration, start: 0)
            l.srcEnd = min(c.sourceDuration, 6); l.scale = 0.42; l.x = 0.7; l.y = 0.28; l.volume = 0
            p.layers = [l]
        }
        p.aspect = .portrait
        store.save(p)
        Diag.shared.log("تجربة: حُفظ \(p.clips.count) مقاطع، المخزن فيه \(store.project(p.id)?.clips.count ?? -1)")
        path = [p.id]
    }
}
