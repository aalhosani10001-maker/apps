import SwiftUI

@main
struct FahisApp: App {
    var body: some Scene { WindowGroup { WebHost().ignoresSafeArea().onOpenURL { Inbox.shared.add($0) } } }
}
struct WebHost: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> WebController { WebController() }
    func updateUIViewController(_ c: WebController, context: Context) {}
}
