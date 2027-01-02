import SwiftUI

func installCrashNote() {
    NSSetUncaughtExceptionHandler { e in
        UserDefaults.standard.set("\(e.name.rawValue): \(e.reason ?? "")", forKey: "lastCrash")
        UserDefaults.standard.synchronize()
    }
}

enum Args {
    static let list = ProcessInfo.processInfo.arguments
    static func has(_ s: String) -> Bool { list.contains(s) }
    static func value(_ s: String) -> String? { list.firstIndex(of: s).flatMap { list.indices.contains($0 + 1) ? list[$0 + 1] : nil } }
}

final class Model: ObservableObject {
    @Published var cfg: Config { didSet { if oldValue != cfg { save() } } }
    @Published var report = SharedBox.report()
    @Published var enabled = Model.isEnabled
    private var timer: Timer?

    init() {
        if Args.has("-seed") {   // للاختبار: بيانات تشبه استعمال حقيقي
            var s = Config()
            s.updated = Date()
            s.shortcuts += [Shortcut(key: "1", text: "aziz.work@schs.ae"), Shortcut(key: "2", text: "aziz10@gmail.com"), Shortcut(), Shortcut(key: "3", text: "")]
            s.symbols = ["ar": ["ح": "❤️", "1": "aziz.work@schs.ae", "2": "aziz10@gmail.com"], "en": ["a": "❤️"]]
            SharedBox.save(s)
        }
        hf_mark("config")
        var c = SharedBox.config()
        hf_mark("screens")
        if let t = Args.value("-theme") { c.theme = t }
        cfg = c
    }
    private func save() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: false) { [weak self] _ in self?.flush() }
    }
    func flush() {
        guard timer != nil else { return }
        timer?.invalidate(); timer = nil
        var c = cfg
        c.updated = Date()
        SharedBox.save(c)
    }
    func refresh() {
        report = SharedBox.report()
        enabled = Model.isEnabled
        let c = SharedBox.config()
        if timer == nil, c.updated > cfg.updated, c != cfg { cfg = c }
    }
    /// هل أضاف المستخدم الكيبورد من إعدادات الآيفون؟
    static var isEnabled: Bool {
        let list = UserDefaults.standard.object(forKey: "AppleKeyboards") as? [String] ?? []
        let mine = (Bundle.main.bundleIdentifier ?? "com.abdelaziz.harfi") + "."
        return list.contains { $0.hasPrefix(mine) }
    }
}

@main
struct HarfiApp: App {
    @StateObject private var model = Model()
    @State private var rescue: Bool
    init() {
        installCrashNote()
        Launch.begin()
        _rescue = State(initialValue: Launch.rescue)
    }
    var body: some Scene {
        WindowGroup {
            Group {
                if rescue { RescueView { rescue = false } }
                else if Args.has("-selftest") { SelfTestView() }
                else if Args.has("-real") { RealKeyboardView() }
                else {
                    RootView().environmentObject(model).onAppear {
                        hf_mark("shown")
                        if Args.has("-crash") { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { let a: [Int] = []; print(a[Args.list.count]) } }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { Launch.settled() }
                    }
                }
            }
            .arabicScreen()
        }
    }
}

extension View {
    /// اتجاه ولغة شاشاتنا فقط، دون لغة الجهاز
    func arabicScreen() -> some View {
        environment(\.layoutDirection, .rightToLeft).environment(\.locale, Locale(identifier: "ar@numbers=latn"))
    }
}
extension Color {
    static let page = Color(uiColor: .systemGroupedBackground)
    static let card = Color(uiColor: .secondarySystemGroupedBackground)
}

struct RootView: View {
    @EnvironmentObject private var model: Model
    @Environment(\.scenePhase) private var phase
    @State private var tab = Int(Args.value("-tab") ?? "") ?? 0

    var body: some View {
        TabView(selection: $tab) {
            HomeView().tabItem { Label("الرئيسية", systemImage: "keyboard") }.tag(0)
            FeaturesView().tabItem { Label("الخواص", systemImage: "switch.2") }.tag(1)
            SymbolsView().tabItem { Label("الرموز", systemImage: "heart.square") }.tag(2)
            TextsView().tabItem { Label("النصوص", systemImage: "text.bubble") }.tag(3)
            LookView().tabItem { Label("المظهر", systemImage: "paintpalette") }.tag(4)
        }
        .tint(.primary)
        .onChange(of: phase) { _, p in if p == .active { model.refresh() } else { model.flush() }; if p == .background { Launch.settled() } }
    }
}

/// هيكل الشاشات: الكيبورد الحي ثابت أعلى الشاشة والخيارات تحته
struct Screen<Top: View, Content: View>: View {
    let title: String
    @ViewBuilder let top: Top
    @ViewBuilder let content: Content
    var body: some View {
        VStack(spacing: 0) {
            Text(title).font(.title2.bold()).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 10)
            top
            ScrollView {
                VStack(alignment: .leading, spacing: 22) { content }.padding(.horizontal, 16).padding(.top, 18).padding(.bottom, 40)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Color.page.ignoresSafeArea())
    }
}

struct Section2<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary).padding(.horizontal, 6)
            VStack(spacing: 0) { content }.background(Color.card, in: .rect(cornerRadius: 20))
        }
    }
}

// MARK: ربط الكيبورد بمربع نص حقيقي
final class TextTarget: NSObject, KeyTarget, UITextViewDelegate {
    weak var view: UITextView?
    weak var core: KeyboardCore?
    private func text(_ a: UITextPosition?, _ b: UITextPosition?) -> String {
        guard let v = view, let a, let b, let r = v.textRange(from: a, to: b) else { return "" }
        return v.text(in: r) ?? ""
    }
    var before: String { text(view?.beginningOfDocument, view?.selectedTextRange?.start) }
    var after: String { text(view?.selectedTextRange?.end, view?.endOfDocument) }
    var selected: String { view?.selectedTextRange.flatMap { view?.text(in: $0) } ?? "" }
    var plain = false
    var mailField = false
    var noFix = false
    var sentences: Bool { true }
    var returnTitle: String { "" }
    var returnActive: Bool { false }
    var showGlobe: Bool { false }
    var fullAccess: Bool { true }
    func insert(_ s: String) { view?.insertText(s) }
    func deleteBack() { view?.deleteBackward() }
    func move(_ n: Int) {
        guard let v = view, let r = v.selectedTextRange, let p = v.position(from: n < 0 ? r.start : r.end, offset: n) else { return }
        v.selectedTextRange = v.textRange(from: p, to: p)
    }
    func nextKeyboard() {}
    func hide() { view?.resignFirstResponder() }
    func textViewDidChange(_ t: UITextView) { core?.sync() }
    func textViewDidChangeSelection(_ t: UITextView) { core?.sync() }
}

final class HostInput: UIInputView, UIInputViewAudioFeedback {
    var enableInputClicksWhenVisible: Bool { true }
    var tall: NSLayoutConstraint? { didSet { invalidateIntrinsicContentSize() } }
    func grow(_ h: CGFloat) { tall?.constant = h; invalidateIntrinsicContentSize() }
    override var intrinsicContentSize: CGSize { CGSize(width: UIView.noIntrinsicMetric, height: (tall?.constant ?? 300) + safeAreaInsets.bottom) }
    override func safeAreaInsetsDidChange() { super.safeAreaInsetsDidChange(); invalidateIntrinsicContentSize() }
}

/// مربع تجربة يستخدم كيبورد حرفي نفسه حتى قبل تفعيله من الإعدادات
struct TryField: UIViewRepresentable {
    @Binding var cfg: Config
    var focus = false
    func makeCoordinator() -> TextTarget { TextTarget() }
    func makeUIView(context: Context) -> UITextView {
        let v = UITextView()
        v.font = .systemFont(ofSize: 19)
        v.backgroundColor = .clear
        v.textAlignment = .natural
        v.accessibilityIdentifier = "try"
        v.textContainerInset = UIEdgeInsets(top: 12, left: 10, bottom: 12, right: 10)
        let core = KeyboardCore()
        core.pad = UIDevice.current.userInterfaceIdiom == .pad
        let host = HostInput(frame: CGRect(x: 0, y: 0, width: 390, height: 300), inputViewStyle: .keyboard)
        host.allowsSelfSizing = true
        host.translatesAutoresizingMaskIntoConstraints = false
        core.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(core)
        let h = core.heightAnchor.constraint(equalToConstant: 300)
        h.priority = UILayoutPriority(999)
        host.tall = h
        NSLayoutConstraint.activate([
            core.leadingAnchor.constraint(equalTo: host.leadingAnchor), core.trailingAnchor.constraint(equalTo: host.trailingAnchor),
            core.topAnchor.constraint(equalTo: host.topAnchor), core.bottomAnchor.constraint(equalTo: host.safeAreaLayoutGuide.bottomAnchor), h,
        ])
        core.onHeight = { [weak host] in host?.grow($0) }
        let t = context.coordinator
        t.view = v
        t.core = core
        v.delegate = t
        v.inputView = host
        core.apply(cfg)
        host.backgroundColor = core.theme.bg
        core.target = t
        core.onConfig = { [weak host, weak core] c in
            host?.backgroundColor = core?.theme.bg
            DispatchQueue.main.async { cfg = c }
        }
        core.appeared()
        if focus { DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { v.becomeFirstResponder() } }
        return v
    }
    func updateUIView(_ v: UITextView, context: Context) {
        guard let core = context.coordinator.core else { return }
        core.systemDark = context.environment.colorScheme == .dark
        if core.cfg != cfg { core.apply(cfg); core.sync() }
        (v.inputView as? HostInput)?.backgroundColor = core.theme.bg
    }
}

/// كيبورد حي للمعاينة أو لاختيار مفتاح
struct LiveKeyboard: UIViewRepresentable {
    let cfg: Config
    var lang: String?
    var picked = ""
    var onPick: ((String) -> Void)?
    var onLang: ((String) -> Void)?

    final class Box: KeyTarget {
        var text = ""
        var before: String { text }
        var after: String { "" }
        var selected: String { "" }
        var plain: Bool { false }
        var noFix: Bool { false }
        var sentences: Bool { false }
        var returnTitle: String { "" }
        var returnActive: Bool { false }
        var showGlobe: Bool { false }
        var fullAccess: Bool { true }
        func insert(_ s: String) { text += s }
        func deleteBack() { if !text.isEmpty { text.removeLast() } }
        func move(_ n: Int) {}
        func nextKeyboard() {}
        func hide() {}
    }
    func makeCoordinator() -> Box { Box() }
    func makeUIView(context: Context) -> KeyboardCore {
        let c = KeyboardCore()
        c.layer.cornerRadius = 22
        c.apply(cfg)
        c.target = context.coordinator
        return c
    }
    func updateUIView(_ c: KeyboardCore, context: Context) {
        var cfg = cfg
        if Args.has("-say") { cfg.emails = ["abdelaziz.media@gmail.com", "abdelaziz@example.ae"]; cfg.atKey = Args.has("-at") }
        c.systemDark = context.environment.colorScheme == .dark
        if let l = lang, c.langID != l { c.use(lang: l) }
        c.keys.picked = picked
        c.keys.onPick = onPick.map { f in { k in f(k.base) } }
        if Args.has("-gifs"), c.panel == nil { DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { if c.panel == nil { let p = GifPanel(core: c, query: Args.value("-gq") ?? ""); c.open(p); if let g = Args.value("-gg").flatMap(Int.init) { p.go(g) } } } }
        if let s = Args.value("-say"), context.coordinator.text.isEmpty {
            let b = context.coordinator
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                if let l = Args.value("-lang") { c.use(lang: l) }
                b.text = s; c.sync(force: true)
            }
        }
        if let d = Args.value("-hold"), onPick == nil { DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { c.keys.demoHold(d) } }
        if c.cfg != cfg { c.apply(cfg) } else { c.keys.setNeedsDisplay() }
    }
    func sizeThatFits(_ p: ProposedViewSize, uiView: KeyboardCore, context: Context) -> CGSize? {
        CGSize(width: p.width ?? 380, height: uiView.wantedHeight)
    }
}
