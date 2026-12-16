import SwiftUI
import WidgetKit

@main
struct KhatwatiApp: App {
    private let args = ProcessInfo.processInfo.arguments
    var body: some Scene {
        WindowGroup {
            Group {
                if args.contains("-gallery") { GalleryView() } else { HomeView(demo: args.contains("-demo")) }
            }
            .environment(\.layoutDirection, .rightToLeft)
            .environment(\.locale, Locale(identifier: "ar@numbers=latn"))
            .fontDesign(.rounded)
        }
    }
}

struct HomeView: View {
    let demo: Bool
    @AppStorage("goal") private var goal = 10_000
    @AppStorage("weight") private var weight = 80
    @Environment(\.scenePhase) private var phase
    @Environment(\.openURL) private var openURL
    @State private var data: Snapshot?
    @State private var problem: String?
    @State private var showSettings = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("خطواتي").font(.system(size: 30, weight: .bold))
                    Spacer()
                    Button { showSettings = true } label: {
                        Image(systemName: "slider.horizontal.3").font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(Color.ink).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("الإعدادات")
                }
                if let data {
                    StepsView(data: data, size: .large, goal: goal, weight: Double(weight))
                        .frame(height: 370).padding(20).background(Color.card, in: .rect(cornerRadius: 28))
                    summary(data)
                } else if problem != nil {
                    access
                } else {
                    ProgressView().frame(maxWidth: .infinity, minHeight: 300)
                }
                Text("لإضافة الودجت: اضغط مطولاً على الشاشة الرئيسية، ثم تعديل، ثم إضافة ودجت، وابحث عن خطواتي.")
                    .font(.system(size: 14)).foregroundStyle(Color.soft).padding(.horizontal, 4)
            }
            .padding(20)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(Color.ink)
        .background(Color.page.ignoresSafeArea())
        .sheet(isPresented: $showSettings) {
            SettingsView(goal: $goal, weight: $weight, problem: problem)
                .environment(\.layoutDirection, .rightToLeft)
        }
        .task(id: phase) {
            guard phase == .active else { return }
            await refresh()
            share()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5))
                if Task.isCancelled { return }
                let first = data == nil
                await refresh()
                if first && data != nil { share() }
            }
        }
        .onChange(of: phase) { _, p in
            if p == .background { share() }
        }
        .onChange(of: [goal, weight]) { share() }
    }

    /// خارج الخيط الرئيسي: قد ينتظر خدمة الودجت في النظام
    private func share() {
        let info = SharedInfo(goal: goal, weight: weight, snapshot: data, savedAt: Date())
        Task.detached(priority: .utility) {
            SharedBox.save(info)
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    private func refresh() async {
        if demo { data = .demo(); return }
        do {
            let s = try await StepsReader.read()
            withAnimation { data = s }
            problem = nil
        } catch {
            let e = error as NSError
            problem = "\(e.domain) \(e.code)"
            if StepsReader.deniedByUser { data = nil }
        }
    }

    private func summary(_ d: Snapshot) -> some View {
        let past = d.week.dropLast().map(\.steps).filter { $0 > 0 }
        let average = past.isEmpty ? 0 : past.reduce(0, +) / past.count
        let best = d.week.max { $0.steps < $1.steps }
        return VStack(spacing: 0) {
            line("متوسط الأيام السابقة", average == 0 ? "—" : Fmt.int(average))
            Divider()
            line("أفضل يوم", best.map { $0.steps == 0 ? "—" : "\(Fmt.day($0.date))  \(Fmt.int($0.steps))" } ?? "—")
            Divider()
            line("أيام وصلت فيها الهدف", "\(d.week.filter { $0.steps >= goal }.count) من 7")
        }
        .padding(.horizontal, 20).padding(.vertical, 4)
        .background(Color.card, in: .rect(cornerRadius: 28))
    }

    private func line(_ name: String, _ value: String) -> some View {
        HStack {
            Text(name).foregroundStyle(Color.soft)
            Spacer()
            Text(value).fontWeight(.semibold)
        }
        .font(.system(size: 16)).padding(.vertical, 14)
    }

    private var access: some View {
        VStack(spacing: 16) {
            Image(systemName: "figure.walk").font(.system(size: 44, weight: .semibold)).foregroundStyle(Color.move)
            Text("اسمح للتطبيق بقراءة الحركة واللياقة حتى تظهر خطواتك").font(.system(size: 17, weight: .medium)).multilineTextAlignment(.center)
            Button {
                if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) }
            } label: {
                Text("افتح إعدادات الآيفون").fontWeight(.semibold).foregroundStyle(.white)
            }
            .buttonStyle(.borderedProminent).tint(Color(red: 0.145, green: 0.388, blue: 0.922)).controlSize(.large)
        }
        .padding(28).frame(maxWidth: .infinity).background(Color.card, in: .rect(cornerRadius: 28))
    }
}

struct SettingsView: View {
    @Binding var goal: Int
    @Binding var weight: Int
    let problem: String?
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Stepper("الهدف: \(Fmt.int(goal)) خطوة", value: $goal, in: 1000...60000, step: 500)
                    Stepper("الوزن: \(weight) كيلو", value: $weight, in: 30...250)
                } footer: {
                    Text("الوزن لحساب الحرق فقط.")
                }
                Section {
                    Button(copied ? "تم النسخ" : "نسخ سجل التشخيص") {
                        UIPasteboard.general.string = report
                        copied = true
                    }
                } footer: {
                    Text("الأرقام من حساس الآيفون، فتُحسب والجوال معك. الحرق تقديري.")
                }
            }
            .navigationTitle("الإعدادات")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("تم") { dismiss() } } }
        }
        .fontDesign(.rounded)
        .presentationDetents([.medium, .large])
    }

    private var widgetLine: String {
        guard let r = SharedBox.report() else { return "لا تقرير" }
        return "\(r.text) — \(Fmt.time(r.date))"
    }

    private var report: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        return "خطواتي \(v)\nالنظام: \(UIDevice.current.systemVersion)\nالإذن: \(StepsReader.deniedByUser ? "مرفوض" : "غير مرفوض")\nآخر خطأ: \(problem ?? "لا يوجد")\nالقنوات: \(SharedBox.channels)\nالودجت: \(widgetLine)"
    }
}

/// معرض للقطات المحاكي فقط: الودجت بمقاساته الحقيقية وحالاته
struct GalleryView: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                HStack(spacing: 14) {
                    tile(StepsView(data: .demo(), size: .small), 158, 158)
                    tile(StepsView(data: .demo(steps: 23456, floors: 118, meters: 17820), size: .small), 158, 158)
                }
                tile(StepsView(data: .demo(), size: .medium), 338, 158)
                tile(StepsView(data: .demo(), size: .large), 338, 354)
                tile(StepsView(data: .demo(steps: 23456, floors: 118, meters: 17820), size: .medium), 338, 158)
                HStack(spacing: 14) {
                    tile(StepsView(data: .demo(steps: 0, floors: 0, meters: 0), size: .small), 158, 158)
                    tile(NeedsAccessView(), 158, 158)
                }
            }
            .padding(.vertical, 8).frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(ProcessInfo.processInfo.arguments.contains("-bottom") ? .bottom : .top)
        .background(Color.page.ignoresSafeArea())
    }
    private func tile(_ v: some View, _ w: CGFloat, _ h: CGFloat) -> some View {
        v.padding(16).frame(width: w, height: h).background(Color.card, in: .rect(cornerRadius: 24))
    }
}
