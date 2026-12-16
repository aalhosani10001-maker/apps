import SwiftUI

/// يحفظ سبب آخر عطل ليظهر في سجل التشخيص
func installCrashNote() {
    NSSetUncaughtExceptionHandler { e in
        UserDefaults.standard.set("\(e.name.rawValue): \(e.reason ?? "")", forKey: "lastCrash")
        UserDefaults.standard.synchronize()
    }
}

@main
struct KhatwatiApp: App {
    private static let args = ProcessInfo.processInfo.arguments
    @StateObject private var model = Model(demo: args.contains("-demo"))

    init() { installCrashNote() }

    var body: some Scene {
        WindowGroup {
            Group {
                if Self.args.contains("-gallery") { GalleryView() } else { RootView() }
            }
            .environmentObject(model)
            .arabicScreen()
        }
    }
}

extension View {
    /// اتجاه ولغة شاشاتنا فقط، دون لغة الجهاز
    func arabicScreen() -> some View {
        environment(\.layoutDirection, .rightToLeft)
            .environment(\.locale, Locale(identifier: "ar@numbers=latn"))
            .fontDesign(.rounded)
    }

    func card(_ padding: CGFloat = 20) -> some View {
        self.padding(padding).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.card, in: .rect(cornerRadius: 28))
    }
}

struct RootView: View {
    @EnvironmentObject private var model: Model
    @Environment(\.scenePhase) private var phase
    @State private var tab = ProcessInfo.processInfo.arguments.firstIndex(of: "-tab").flatMap { i in
        ProcessInfo.processInfo.arguments.indices.contains(i + 1) ? Int(ProcessInfo.processInfo.arguments[i + 1]) : nil
    } ?? 0

    var body: some View {
        TabView(selection: $tab) {
            TodayView(tab: $tab).tabItem { Label("اليوم", systemImage: "figure.walk") }.tag(0)
            HistoryView().tabItem { Label("السجل", systemImage: "chart.bar.fill") }.tag(1)
            WorkoutsView().tabItem { Label("التمارين", systemImage: "stopwatch.fill") }.tag(2)
            WeightView().tabItem { Label("الوزن", systemImage: "scalemass.fill") }.tag(3)
            ChallengesView().tabItem { Label("التحديات", systemImage: "trophy.fill") }.tag(4)
        }
        .tint(Color.move)
        .task(id: phase) {
            guard phase == .active else { return }
            await model.refreshAll()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5))
                if Task.isCancelled { return }
                await model.refreshToday()
            }
        }
        .onChange(of: phase) { _, p in if p == .background { model.share() } }
        .sheet(isPresented: Binding(get: { !model.newBadges.isEmpty }, set: { if !$0 { model.newBadges = [] } })) {
            NewBadgesView(badges: model.newBadges).arabicScreen()
        }
    }
}

/// إطار موحد: عنوان كبير وأزرار جانبية
struct Screen<Content: View, Side: View>: View {
    let title: String
    @ViewBuilder let side: Side
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text(title).font(.system(size: 30, weight: .bold))
                    Spacer()
                    side
                }
                .frame(minHeight: 44)
                content
            }
            .padding(20)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(Color.ink)
        .background(Color.page.ignoresSafeArea())
    }
}

struct MainButton: View {
    let title: String
    var icon: String?
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let icon { Image(systemName: icon) }
                Text(title)
            }
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(Color.solid, in: .capsule)
        }
        .buttonStyle(.plain)
    }
}

struct IconButton: View {
    let icon: String, label: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 18, weight: .semibold)).foregroundStyle(Color.ink)
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// شبكة مباشرة غير كسولة: العناصر قليلة، والكسولة تعيد حساب ارتفاعها داخل التمرير
struct TileGrid<Item: Identifiable, Tile: View>: View {
    let items: [Item], columns: Int
    var spacing: CGFloat = 10
    @ViewBuilder let tile: (Item) -> Tile

    var body: some View {
        VStack(spacing: spacing) {
            ForEach(Array(stride(from: 0, to: items.count, by: columns)), id: \.self) { start in
                HStack(alignment: .top, spacing: spacing) {
                    ForEach(0..<columns, id: \.self) { c in
                        if start + c < items.count { tile(items[start + c]).frame(maxWidth: .infinity) }
                        else { Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                    }
                }
            }
        }
    }
}

/// رقم مع وصفه
struct Fact: View {
    let name: String, value: String
    var unit = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name).font(.system(size: 14)).foregroundStyle(Color.soft)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value).font(.system(size: 22, weight: .semibold)).contentTransition(.numericText())
                if !unit.isEmpty { Text(unit).font(.system(size: 14)).foregroundStyle(Color.soft) }
            }
        }
        .lineLimit(1).minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct ProgressLine: View {
    let value: Double
    var height: CGFloat = 10
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.ink.opacity(0.1))
                if value > 0 { Capsule().fill(Color.move).frame(width: max(height, g.size.width * min(1, value))) }
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

struct ShareItem: Identifiable { let id = UUID(); let value: Any }

struct ShareSheet: UIViewControllerRepresentable {
    let item: Any
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: [item], applicationActivities: nil) }
    func updateUIViewController(_ c: UIActivityViewController, context: Context) {}
}
