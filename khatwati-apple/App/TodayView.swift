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
                TileGrid(items: facts, columns: 2, spacing: 16) { Fact(name: $0.name, value: $0.value, unit: $0.unit) }
            }
        }
        .card()
    }

    private struct Reading: Identifiable {
        let name: String, value: String, unit: String
        var id: String { name }
        init(_ n: String, _ v: String, _ u: String) { name = n; value = v; unit = u }
    }

    private func list(_ v: Vitals) -> [Reading] {
        var f: [Reading] = []
        if let h = v.heart { f.append(Reading("نبض القلب\(v.heartAt.map { " \(Fmt.time($0))" } ?? "")", "\(h)", "نبضة")) }
        if let r = v.resting { f.append(Reading("النبض وقت الراحة", "\(r)", "نبضة")) }
        if let s = v.sleepMinutes { f.append(Reading("نوم آخر ليلة", Fmt.duration(s), "")) }
        if let o = v.oxygen { f.append(Reading("أكسجين الدم", "\(o)%", "")) }
        if model.versusYesterday != nil, let m = model.today.minutes { f.append(Reading("دقائق التمرين", "\(m)", "د")) }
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
                Text(p.hasSuffix(" 4") ? "توقيع التطبيق لا يسمح بالصحة، فيكمل بحساس الآيفون." : "ما تم الربط. جرّب مرة ثانية. (رمز \(p.split(separator: " ").last ?? ""))")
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
