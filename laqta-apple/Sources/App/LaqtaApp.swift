import SwiftUI

@main
struct LaqtaApp: App {
    @StateObject private var store = ProjectStore()

    init() {
        Diag.shared.installCrashHandlers()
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
        p.clips = clips
        p.aspect = .portrait
        store.save(p)
        Diag.shared.log("تجربة: حُفظ \(p.clips.count) مقاطع، المخزن فيه \(store.project(p.id)?.clips.count ?? -1)")
        path = [p.id]
    }
}
