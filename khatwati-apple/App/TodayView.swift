import SwiftUI

struct TodayView: View {
    @EnvironmentObject private var model: Model
    @Environment(\.openURL) private var openURL
    @Binding var tab: Int
    @State private var settings = false
    @State private var connecting = false

    var body: some View {
        Screen(title: "خطواتي") {
            IconButton(icon: "gearshape.fill", label: "الإعدادات") { settings = true }
        } content: {
            if model.problem != nil && model.today.steps == 0 { access }
            else {
                StepsView(data: model.snapshot, size: .large, goal: model.goal, weight: model.weight)
                    .frame(height: 370).card()
                    .onTapGesture { tab = 1 }
            }
            HStack(spacing: 16) {
                Fact(name: "أيام متتالية للهدف", value: "\(model.streak)")
                if let d = model.versusYesterday {
                    Fact(name: "عن أمس بنفس الوقت", value: d == 0 ? "نفسه" : Fmt.int(abs(d)), unit: d == 0 ? "" : d > 0 ? "أكثر" : "أقل")
                } else if let m = model.today.minutes {
                    Fact(name: "دقائق التمرين", value: "\(m)")
                }
            }
            .card()
            if model.healthOn { body(model.vitals) } else { connect }
            MainButton(title: model.active == nil ? "ابدأ تمريناً" : "ارجع للتمرين", icon: "play.fill") { tab = 2 }
        }
        .sheet(isPresented: $settings) { SettingsView().environmentObject(model).arabicScreen() }
    }

    private func body(_ v: Vitals) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Image(systemName: v.watch == nil ? "heart.fill" : "applewatch").foregroundStyle(Color.move)
                Text(v.watch == nil ? "الصحة" : "الصحة والساعة").font(.system(size: 17, weight: .semibold))
            }
            let facts = list(v)
            if facts.isEmpty {
                Text("مربوط بالصحة. بيانات القلب والنوم تظهر هنا إذا كانت عندك ساعة.")
                    .font(.system(size: 15)).foregroundStyle(Color.soft)
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible())], alignment: .leading, spacing: 16) {
                    ForEach(facts, id: \.0) { Fact(name: $0.0, value: $0.1, unit: $0.2) }
                }
            }
        }
        .card()
    }

    private func list(_ v: Vitals) -> [(String, String, String)] {
        var f: [(String, String, String)] = []
        if let h = v.heart { f.append(("نبض القلب\(v.heartAt.map { " \(Fmt.time($0))" } ?? "")", "\(h)", "نبضة")) }
        if let r = v.resting { f.append(("النبض وقت الراحة", "\(r)", "نبضة")) }
        if let s = v.sleepMinutes { f.append(("نوم آخر ليلة", Fmt.duration(s), "")) }
        if let o = v.oxygen { f.append(("أكسجين الدم", "\(o)%", "")) }
        if model.versusYesterday != nil, let m = model.today.minutes { f.append(("دقائق التمرين", "\(m)", "د")) }
        return f
    }

    private var connect: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "applewatch").foregroundStyle(Color.move)
                Text("اربط الصحة والساعة").font(.system(size: 17, weight: .semibold))
            }
            Text("يجيب سجلك القديم ووزنك، وخطوات ساعتك ونبضك ونومك إن وُجدت.")
                .font(.system(size: 15)).foregroundStyle(Color.soft)
            MainButton(title: connecting ? "جارٍ الربط" : "ربط الصحة", icon: "heart.fill") {
                connecting = true
                Task { await model.connectHealth(); connecting = false }
            }
            .disabled(connecting)
            if let p = model.healthProblem {
                Text("ما تم الربط. غالباً توقيع التطبيق لا يسمح بالصحة. التطبيق يكمل بحساس الآيفون. (\(p))")
                    .font(.system(size: 14)).foregroundStyle(Color.soft)
            }
        }
        .card()
    }

    private var access: some View {
        VStack(spacing: 16) {
            Image(systemName: "figure.walk").font(.system(size: 44, weight: .semibold)).foregroundStyle(Color.move)
            Text("اسمح للتطبيق بقراءة الحركة واللياقة حتى تظهر خطواتك").font(.system(size: 17, weight: .medium)).multilineTextAlignment(.center)
            MainButton(title: "افتح إعدادات الآيفون") {
                if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) }
            }
        }
        .card(24)
    }
}
