import SwiftUI

@main
struct KashifApp: App {
    var body: some Scene { WindowGroup { WebHost().ignoresSafeArea() } }
}
struct WebHost: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> WebController { WebController() }
    func updateUIViewController(_ c: WebController, context: Context) {}
}
