import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject private var model: Model
    @Environment(\.dismiss) private var dismiss
    @State private var share: ShareItem?
    @State private var importing = false
    @State private var note: String?
    @State private var target = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("الأهداف") {
                    Stepper("الخطوات: \(Fmt.int(model.goal))", value: $model.goal, in: 1000...60000, step: 500)
                    HStack {
                        Text("الوزن المستهدف")
                        Spacer()
                        TextField("كيلو", text: $target).keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 90)
                            .onChange(of: target) { _, t in
                                if t.isEmpty { model.targetWeight = 0 } else if let v = decimal(t), (30...300).contains(v) { model.targetWeight = v }
                            }
                    }
                    Stepper(model.height > 0 ? "الطول: \(model.height) سم" : "الطول: غير محدد", onIncrement: { model.height = model.height == 0 ? 170 : min(230, model.height + 1) },
                            onDecrement: { model.height = model.height == 0 ? 170 : max(100, model.height - 1) })
                }
                Section {
                    if model.healthOn {
                        Label("مربوط بالصحة", systemImage: "checkmark.circle.fill")
                        Label(model.vitals.watch.map { "تصل بيانات من \($0)" } ?? "لم تصل بيانات ساعة بعد", systemImage: "applewatch")
                    } else {
                        Button("ربط الصحة والساعة") { Task { await model.connectHealth() } }
                    }
                    if let p = model.healthProblem { Text("رمز: \(p)").foregroundStyle(Color.soft) }
                } header: { Text("الصحة والساعة") } footer: {
                    Text("بيانات ساعة أبل تصل عن طريق تطبيق الصحة. لتغيير الأذونات افتح الصحة، ثم صورتك، ثم التطبيقات.")
                }
                Section("التذكيرات") {
                    Toggle("ذكّرني بهدف الخطوات", isOn: $model.moveReminder)
                    if model.moveReminder {
                        Picker("الوقت", selection: $model.moveHour) { ForEach(8..<24, id: \.self) { Text("\($0):00").tag($0) } }
                    }
                    Toggle("ذكّرني بقياس الوزن", isOn: $model.weighReminder)
                    if model.weighReminder {
                        Picker("اليوم", selection: $model.weighDay) {
                            ForEach(Array(["الأحد", "الاثنين", "الثلاثاء", "الأربعاء", "الخميس", "الجمعة", "السبت"].enumerated()), id: \.offset) { i, n in Text(n).tag(i + 1) }
                        }
                    }
                }
                Section {
                    Button("نسخة احتياطية") { share = model.backupFile().map { ShareItem(value: $0) } }
                    Button("استرجاع نسخة") { importing = true }
                    Button("تصدير جدول السجل") { share = model.tableFile().map { ShareItem(value: $0) } }
                } header: { Text("بياناتك") } footer: { Text("كل بياناتك محفوظة على جهازك فقط. خذ نسخة قبل حذف التطبيق.") }
                Section {
                    Button("نسخ سجل التشخيص") { UIPasteboard.general.string = model.report; note = "تم النسخ" }
                } footer: { Text("الحرق تقديري إلا إذا وصل مقاساً من الساعة.") }
            }
            .navigationTitle("الإعدادات")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("تم") { dismiss() } } }
        }
        .onAppear { target = model.targetWeight > 0 ? Fmt.one(model.targetWeight) : "" }
        .sheet(item: $share) { ShareSheet(item: $0.value) }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { r in
            if case .success(let u) = r { note = model.restore(u) ? "رجعت بياناتك" : "هذا الملف ليس نسخة من خطواتي" }
        }
        .alert(note ?? "", isPresented: Binding(get: { note != nil }, set: { if !$0 { note = nil } })) { Button("تمام") {} }
    }
}
