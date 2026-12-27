import SwiftUI
import LocalAuthentication

@main
struct BitaqatiApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var store = Store.shared
    init() {
        NSSetUncaughtExceptionHandler { e in UserDefaults.standard.set("\(e.name.rawValue): \(e.reason ?? "")", forKey: "lastCrash") }
    }
    var body: some Scene { WindowGroup { RootView().environmentObject(store).arabicScreen() } }
}

struct RootView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.scenePhase) private var phase
    @State private var locked = Store.shared.prefs.lock
    @State private var tab: Int = {
        let a = ProcessInfo.processInfo.arguments
        return a.firstIndex(of: "-tab").flatMap { a.indices.contains($0 + 1) ? Int(a[$0 + 1]) : nil } ?? 0
    }()

    var body: some View {
        TabView(selection: $tab) {
            HomeView().tabItem { Label("البطاقات", systemImage: "creditcard.fill") }.tag(0)
            ListView().tabItem { Label("العمليات", systemImage: "list.bullet") }.tag(1)
            ReportView().tabItem { Label("التقرير", systemImage: "chart.bar.xaxis") }.tag(2)
            SettingsView().tabItem { Label("الإعدادات", systemImage: "gearshape.fill") }.tag(3)
        }
        .tint(Color.accent)
        .sheet(isPresented: Binding(get: { store.picking != nil && !locked }, set: { if !$0 { store.picking = nil } })) {
            PickView().environmentObject(store).arabicScreen()
        }
        .fullScreenCover(isPresented: Binding(get: { !store.prefs.welcomed && store.picking == nil }, set: { _ in })) {
            WelcomeView().environmentObject(store).arabicScreen()
        }
        #if DEBUG
        .task { await Probe.run() }
        #endif
        .overlay { if locked { LockView(open: unlock) } }
        .onChange(of: phase) { _, p in
            if p == .background, store.prefs.lock { locked = true }
            if p == .active, locked { unlock() }
        }
    }

    private func unlock() {
        LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "لفتح مصاريفك") { ok, _ in
            if ok { Task { @MainActor in locked = false } }
        }
    }
}

struct LockView: View {
    let open: () -> Void
    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "lock.fill").font(.system(size: 40)).foregroundStyle(Color.accent)
            Text("بطاقاتي مقفلة").font(.title2.bold())
            MainButton(title: "افتح", action: open).frame(width: 200)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.page.ignoresSafeArea())
    }
}

// MARK: الألوان والقطع المشتركة

extension Color {
    init(hex: UInt32) { self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255) }
    init(_ l: UInt32, _ d: UInt32) { self.init(UIColor { UIColor(Color(hex: $0.userInterfaceStyle == .dark ? d : l)) }) }
    static let page = Color(0xEEF1F5, 0x0C1118), card = Color(0xFFFFFF, 0x171E28), ink = Color(0x111B2B, 0xEFF3F8)
    static let soft = Color(0x5A6678, 0x9BA8BA), accent = Color(0x0B6B5D, 0x3CC4AC), solid = Color(0x0B6B5D, 0x127A6A), warn = Color(0xA84A00, 0xFFA45C)
}

enum Palette {
    static let cards: [UInt32] = [0x0F4C5C, 0x5B2A4E, 0x1F3A7A, 0x7A3B12, 0x2F4B26, 0x3B3F4A, 0x7A1F2B, 0x4B3A8C]
    static let cats: [(UInt32, UInt32)] = [(0x1E8E5A, 0x4CC98C), (0xB5651D, 0xE39A55), (0x8A5A44, 0xC9957C), (0x3A6EA5, 0x78ACE0), (0x7D4FB5, 0xB08DE0), (0xC0392B, 0xF0796C),
        (0x0E8FA8, 0x4CC6DD), (0x64748B, 0x9DB0C9), (0xC2417E, 0xEE82B2), (0x2E9C9C, 0x62D0D0), (0xA08512, 0xDCC04C), (0x737A85, 0xA7AFBB)]
    static func cat(_ i: Int) -> Color { let c = cats[((i % cats.count) + cats.count) % cats.count]; return Color(c.0, c.1) }
    static func card(_ i: Int) -> Color { Color(hex: cards[((i % cards.count) + cards.count) % cards.count]) }
}
extension Optional where Wrapped == Cat {
    var tint: Color { self.map { Palette.cat($0.color) } ?? .soft }
    var title: String { self?.name ?? "بلا تصنيف" }
    var symbol: String { self?.icon ?? "questionmark" }
}

extension View {
    func arabicScreen() -> some View { environment(\.layoutDirection, .rightToLeft).environment(\.locale, Fmt.ar) }
    func panel(_ p: CGFloat = 18) -> some View {
        padding(p).frame(maxWidth: .infinity, alignment: .leading).background(Color.card, in: .rect(cornerRadius: 20))
    }
}

/// شاشة بعنوان كبير وعرض مريح على الآيباد
struct Screen<Side: View, Content: View>: View {
    let title: String
    @ViewBuilder let side: Side
    @ViewBuilder let content: Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack { Text(title).font(.largeTitle.bold()); Spacer(); side }.frame(minHeight: 44)
                content
            }
            .padding(.horizontal, 18).padding(.vertical, 12).frame(maxWidth: 640).frame(maxWidth: .infinity)
        }
        .foregroundStyle(Color.ink).background(Color.page.ignoresSafeArea())
    }
}

struct MainButton: View {
    let title: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.headline).foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 50).background(Color.solid, in: .rect(cornerRadius: 14))
        }.buttonStyle(.plain)
    }
}

struct Amount: View {
    let fils: Int
    var size: CGFloat = 17
    var weight: Font.Weight = .semibold
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(Fmt.money(fils)).font(.system(size: size, weight: weight)).monospacedDigit()
            Text("درهم").font(.system(size: max(12, size * 0.5)))
        }
        .lineLimit(1).minimumScaleFactor(0.6).accessibilityElement(children: .combine)
    }
}

/// التنقل بين الأشهر
struct PeriodBar: View {
    @EnvironmentObject private var store: Store
    @Binding var offset: Int
    var body: some View {
        HStack {
            step("chevron.right", "الشهر السابق") { offset -= 1 }
            Spacer()
            Text(store.period(offset).title).font(.headline)
            Spacer()
            step("chevron.left", "الشهر التالي") { offset += 1 }.disabled(offset >= 0).opacity(offset >= 0 ? 0.25 : 1)
        }
        .background(Color.card, in: .rect(cornerRadius: 14))
    }
    private func step(_ i: String, _ l: String, _ a: @escaping () -> Void) -> some View {
        Button(action: a) { Image(systemName: i).fontWeight(.semibold).frame(width: 52, height: 46).contentShape(Rectangle()) }
            .buttonStyle(.plain).foregroundStyle(Color.accent).accessibilityLabel(l)
    }
}

/// شريط واحد مقسوم بألوان التصنيفات
struct SplitBar: View {
    let parts: [(Color, Double)]
    var height: CGFloat = 12
    var body: some View {
        Canvas { c, s in
            let sum = max(0.0001, parts.reduce(0) { $0 + $1.1 }), gap = 2.0
            var x = 0.0
            for (color, v) in parts where v > 0 {
                let w = s.width * v / sum
                c.fill(Path(CGRect(x: x, y: 0, width: max(1, w - gap), height: s.height)), with: .color(color)); x += w
            }
        }
        .frame(height: height).background(Color.soft.opacity(0.15)).clipShape(.rect(cornerRadius: 4))
        .scaleEffect(x: -1).accessibilityHidden(true)
    }
}

struct TxnRow: View {
    @EnvironmentObject private var store: Store
    let t: Txn
    var showCard = true
    var body: some View {
        let c = store.cat(t.cat)
        HStack(spacing: 12) {
            Image(systemName: c.symbol).font(.system(size: 16, weight: .semibold)).foregroundStyle(c.tint)
                .frame(width: 40, height: 40).background(c.tint.opacity(0.14), in: .rect(cornerRadius: 11))
            VStack(alignment: .leading, spacing: 2) {
                Text(t.merchant.isEmpty ? c.title : t.merchant).font(.body.weight(.medium)).lineLimit(1)
                Text([t.merchant.isEmpty ? nil : c.title, showCard ? store.card(t.card)?.name : nil, Fmt.date(t.at, "h:mm a")].compactMap { $0 }.joined(separator: "، "))
                    .font(.footnote).foregroundStyle(t.cat == nil ? Color.warn : .soft).lineLimit(1)
                if !t.note.isEmpty { Text(t.note).font(.footnote).foregroundStyle(Color.soft).lineLimit(2) }
            }
            Spacer(minLength: 8)
            if t.fils > 0 { Amount(fils: t.fils) } else { Text("أدخل المبلغ").font(.footnote.bold()).foregroundStyle(Color.warn) }
        }
        .foregroundStyle(Color.ink).contentShape(Rectangle())
    }
}

/// صفوف العمليات مجموعة بالأيام
struct DayGroups: View {
    let list: [Txn]
    var showCard = true
    @State private var edit: Txn?
    @EnvironmentObject private var store: Store
    var body: some View {
        let days = Dictionary(grouping: list) { Fmt.cal.startOfDay(for: $0.at) }.sorted { $0.key > $1.key }
        LazyVStack(alignment: .leading, spacing: 18) {
            ForEach(days, id: \.key) { d, rows in
                VStack(alignment: .leading, spacing: 8) {
                    HStack { Text(Fmt.day(d)).font(.subheadline.bold()); Spacer(); Text("\(Fmt.money(Store.sum(rows))) درهم").font(.subheadline) }.foregroundStyle(Color.soft)
                    VStack(spacing: 14) { ForEach(rows) { t in Button { edit = t } label: { TxnRow(t: t, showCard: showCard) }.buttonStyle(.plain) } }.panel(14)
                }
            }
        }
        .sheet(item: $edit) { EditTxn(t: $0).environmentObject(store).arabicScreen() }
    }
}

struct Empty: View {
    let icon: String, title: String, text: String
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 34)).foregroundStyle(Color.accent)
            Text(title).font(.headline)
            Text(text).font(.subheadline).foregroundStyle(Color.soft).multilineTextAlignment(.center)
        }.frame(maxWidth: .infinity).padding(.vertical, 28).panel()
    }
}

struct ShareItem: Identifiable { let id = UUID(); let url: URL }
struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: [url], applicationActivities: nil) }
    func updateUIViewController(_ c: UIActivityViewController, context: Context) {}
}
/// استيراد بالنسخ فقط: الفتح في المكان لا يعمل على جهازه
struct ImportSheet: UIViewControllerRepresentable {
    let done: (URL) -> Void
    func makeCoordinator() -> Pick { Pick(done) }
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let c = UIDocumentPickerViewController(forOpeningContentTypes: [.json, .data], asCopy: true); c.delegate = context.coordinator; return c
    }
    func updateUIViewController(_ c: UIDocumentPickerViewController, context: Context) {}
    final class Pick: NSObject, UIDocumentPickerDelegate {
        let done: (URL) -> Void
        init(_ d: @escaping (URL) -> Void) { done = d }
        func documentPicker(_ c: UIDocumentPickerViewController, didPickDocumentsAt u: [URL]) { if let f = u.first { done(f) } }
    }
}

#if DEBUG
/// يشغّل نفس أوامر الاختصارات بقيم من سطر التشغيل، لفحص المسار في المحاكي فقط
enum Probe {
    static func run() async {
        let a = ProcessInfo.processInfo.arguments
        if let i = a.firstIndex(of: "-pay"), a.indices.contains(i + 1) {
            let p = a[i + 1].components(separatedBy: "|"); let x = LogPaymentIntent(); x.amount = p[0]; x.merchant = p[1]; x.card = p[2]; _ = try? await x.perform()
        }
        if a.contains("-pdf") { _ = await ReportView.pdf(Store.shared, 0, to: URL(fileURLWithPath: "/tmp/bitaqati-ui")) }
        if let i = a.firstIndex(of: "-sms"), a.indices.contains(i + 1) { let x = LogBankMessageIntent(); x.message = a[i + 1]; _ = try? await x.perform() }
    }
}
#endif
