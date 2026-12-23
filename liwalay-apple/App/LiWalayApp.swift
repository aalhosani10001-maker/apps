import SwiftUI

@main
struct LiWalayApp: App {
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        WindowGroup {
            WebHost().ignoresSafeArea()
                .overlay { if phase != .active && Store.shared.locked { PrivacyCover() } }
        }
    }
}

/// يغطي الأرقام في شاشة التنقل بين التطبيقات عند تفعيل القفل
struct PrivacyCover: View {
    var body: some View {
        ZStack {
            Color(red: 0.055, green: 0.204, blue: 0.251)
            Image(systemName: "lock.fill").font(.system(size: 44)).foregroundColor(.white.opacity(0.8))
        }.ignoresSafeArea()
    }
}

struct WebHost: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> WebController { WebController() }
    func updateUIViewController(_ c: WebController, context: Context) {}
}
