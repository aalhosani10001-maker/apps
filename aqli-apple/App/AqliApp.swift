import SwiftUI

@main
struct AqliApp: App {
    @UIApplicationDelegateAdaptor(Hooks.self) private var hooks
    @StateObject private var app = AppModel.shared
    init() {
        NSSetUncaughtExceptionHandler { e in UserDefaults.standard.set("\(e.name.rawValue): \(e.reason ?? "")", forKey: "lastCrash") }
    }
    var body: some Scene { WindowGroup { RootView().environmentObject(app).environmentObject(Downloads.shared).arabicScreen() } }
}

final class Hooks: NSObject, UIApplicationDelegate {
    func application(_ a: UIApplication, handleEventsForBackgroundURLSession id: String, completionHandler: @escaping () -> Void) {
        Downloads.shared.finished = completionHandler
    }
}

struct RootView: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.scenePhase) private var phase

    var body: some View {
        TabView(selection: $app.tab) {
            ChatView().tabItem { Label("المحادثة", systemImage: "bubble.left.and.text.bubble.right.fill") }.tag(0)
            TodosView().tabItem { Label("المتابعات", systemImage: "checklist") }.tag(1).badge(app.mind.todos.filter { t in !t.done && (t.due.map { $0 < Date() } ?? false) }.count)
            MemoryView().tabItem { Label("الذاكرة", systemImage: "tray.full.fill") }.tag(2)
            SkillsView().tabItem { Label("المهارات", systemImage: "wand.and.stars") }.tag(3)
            SettingsView().tabItem { Label("العقل", systemImage: "gearshape.fill") }.tag(4)
        }
        .tint(Color.accent)
        .onChange(of: phase) { _, p in
            if p == .background { app.rest() }
            if p == .active { app.wake() }
        }
        #if DEBUG
        .task { if AppModel.args.contains(where: { $0.hasPrefix("-vault") }) { await Demo.vault(app) } else if AppModel.args.contains("-auto") { await Demo.auto(app) } }
        #endif
        .onOpenURL { app.open($0) }
        .fullScreenCover(isPresented: Binding(get: { !app.mind.prefs.welcomed }, set: { _ in })) { WelcomeView().environmentObject(app).environmentObject(Downloads.shared).arabicScreen() }
        .overlay(alignment: .top) {
            if let t = app.toast {
                Text(t).font(.subheadline.weight(.medium)).foregroundStyle(.white).multilineTextAlignment(.center)
                    .padding(.horizontal, 18).padding(.vertical, 12).background(Color.night, in: .rect(cornerRadius: 16)).padding(.horizontal, 24).padding(.top, 6)
                    .transition(.move(edge: .top).combined(with: .opacity)).accessibilityAddTraits(.isStaticText)
                    .onTapGesture { app.toast = nil }
            }
        }
        .animation(.snappy(duration: 0.25), value: app.toast)
    }
}

// MARK: الألوان والقطع المشتركة

extension Color {
    init(hex: UInt32) { self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255) }
    init(_ l: UInt32, _ d: UInt32) { self.init(UIColor { UIColor(Color(hex: $0.userInterfaceStyle == .dark ? d : l)) }) }
    static let page = Color(0xF2F4F5, 0x0F1214), card = Color(0xFFFFFF, 0x1A1F22), ink = Color(0x15191C, 0xEDF0F2), soft = Color(0x566068, 0x9CA7AF)
    static let accent = Color(0xB63A22, 0xFF8E72), solid = Color(0xB63A22, 0xB8452E), mine = Color(0x22343D, 0x2B4049), night = Color(0x1D2529, 0x2C363B), line = Color(0xDDE2E5, 0x2A3135)
    static let good = Color(0x1D6F4E, 0x66CF9F)
}

extension View {
    func arabicScreen() -> some View { environment(\.layoutDirection, .rightToLeft).environment(\.locale, Locale(identifier: "ar@numbers=latn")) }
    func panel(_ p: CGFloat = 16) -> some View { padding(p).frame(maxWidth: .infinity, alignment: .leading).background(Color.card, in: .rect(cornerRadius: 18)) }
}

struct Screen<Side: View, Content: View>: View {
    let title: String
    @ViewBuilder let side: Side
    @ViewBuilder let content: Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack { Text(title).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader); Spacer(); side }.frame(minHeight: 44)
                content
            }
            .padding(.horizontal, 18).padding(.vertical, 12).frame(maxWidth: 680).frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .foregroundStyle(Color.ink).background(Color.page.ignoresSafeArea())
    }
}

struct MainButton: View {
    let title: String
    var icon: String?
    var quiet = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) { if let icon { Image(systemName: icon) }; Text(title) }
                .font(.headline).foregroundStyle(quiet ? Color.ink : .white).frame(maxWidth: .infinity, minHeight: 50)
                .background(quiet ? Color.line : Color.solid, in: .rect(cornerRadius: 14))
        }.buttonStyle(.plain)
    }
}

struct IconButton: View {
    let icon: String, label: String
    var on = false
    var size: CGFloat = 17
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: size, weight: .semibold)).foregroundStyle(on ? .white : Color.ink)
                .frame(width: 40, height: 40).background(on ? Color.solid : .clear, in: .circle).frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel(label).accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// نافذة سفلية بعنوان وزر إغلاق
struct Sheet<Content: View>: View {
    let title: String
    @Environment(\.dismiss) private var dismiss
    @ViewBuilder let content: Content
    var body: some View {
        VStack(spacing: 0) {
            HStack { Text(title).font(.title3.bold()); Spacer(); IconButton(icon: "xmark", label: "إغلاق", size: 15) { dismiss() } }.padding(.horizontal, 18).padding(.top, 14)
            ScrollView { VStack(alignment: .leading, spacing: 14) { content }.padding(18).frame(maxWidth: 680).frame(maxWidth: .infinity) }.scrollDismissesKeyboard(.interactively)
        }
        .foregroundStyle(Color.ink).background(Color.page.ignoresSafeArea())
    }
}

struct Empty: View {
    let icon: String, title: String, text: String
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 30)).foregroundStyle(Color.accent)
            Text(title).font(.headline)
            Text(text).font(.subheadline).foregroundStyle(Color.soft).multilineTextAlignment(.center)
        }.frame(maxWidth: .infinity).padding(.vertical, 22).panel()
    }
}

struct Field: View {
    let title: String, hint: String
    @Binding var text: String
    var lines = 1...1
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !title.isEmpty { Text(title).font(.subheadline.weight(.semibold)) }
            TextField(hint, text: $text, axis: lines.upperBound > 1 ? .vertical : .horizontal).lineLimit(lines).padding(13)
                .background(Color.card, in: .rect(cornerRadius: 13)).overlay(RoundedRectangle(cornerRadius: 13).stroke(Color.line))
                .accessibilityLabel(title.isEmpty ? hint : title)
        }
    }
}
