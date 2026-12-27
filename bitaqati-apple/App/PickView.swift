import SwiftUI

/// شاشة السؤال: شو كانت هذه الدفعة؟ ضغطة واحدة وتنتقل للتالية
struct PickView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var amount = ""
    @State private var note = ""
    @State private var skipped: Set<UUID> = []
    @State private var newCat = false
    @State private var missing = false
    @FocusState private var typing: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                if let t = store.txn(store.picking) {
                    VStack(spacing: 18) {
                        header(t)
                        choices(t, store.suggest(t))
                        TextField("ملاحظة (اختياري)", text: $note).padding(14).background(Color.card, in: .rect(cornerRadius: 14))
                    }
                    .padding(18).frame(maxWidth: 560).frame(maxWidth: .infinity)
                }
            }
            .foregroundStyle(Color.ink).background(Color.page.ignoresSafeArea())
            .navigationTitle(store.pending.count > 1 ? "باقي \(store.pending.count)" : "شو كانت؟").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { store.picking = nil } }
                ToolbarItem(placement: .primaryAction) { if store.pending.count > 1 { Button("لاحقاً") { if let p = store.picking { skipped.insert(p) }; next() } } }
            }
            .sheet(isPresented: $newCat) { EditCat(c: nil).environmentObject(store).arabicScreen() }
        }
    }

    private func header(_ t: Txn) -> some View {
                        VStack(spacing: 6) {
                            if t.fils > 0 { Amount(fils: t.fils, size: 44, weight: .bold) } else {
                                TextField("المبلغ بالدرهم", text: $amount).focused($typing).keyboardType(.decimalPad).font(.system(size: 34, weight: .bold)).multilineTextAlignment(.center)
                                    .padding(10).background(Color.card, in: .rect(cornerRadius: 14))
                                if missing { Text("اكتب المبلغ أولاً، ثم اختر التصنيف").font(.footnote.bold()).foregroundStyle(Color.warn) }
                                Text(t.orig.map { "بالعملة الأصلية: \(Fmt.money($0)) \(t.cur ?? "")" } ?? "لم يصل المبلغ من النظام، اكتبه").font(.footnote).foregroundStyle(Color.warn)
                            }
                            if !t.merchant.isEmpty { Text(t.merchant).font(.title3.weight(.semibold)).multilineTextAlignment(.center) }
                            Text([store.card(t.card)?.name, "\(Fmt.day(t.at)) \(Fmt.date(t.at, "h:mm a"))"].compactMap { $0 }.joined(separator: "، ")).font(.subheadline).foregroundStyle(Color.soft)
                        }.padding(.top, 8)
    }
    private func choices(_ t: Txn, _ cats: [Cat]) -> some View {
        let learned = store.knows(t)
        return VStack(spacing: 10) {
                            ForEach(Array(stride(from: 0, to: cats.count + 1, by: 3)), id: \.self) { r in
                                HStack(spacing: 10) {
                                    ForEach(r..<(r + 3), id: \.self) { i in
                                        if i < cats.count { tile(cats[i], best: i == 0 && learned) { choose(t, cats[i].id) } }
                                        else if i == cats.count { tile(nil, best: false) { newCat = true } }
                                        else { Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                                    }
                                }
                            }
                        }
    }

    private func tile(_ c: Cat?, best: Bool, _ act: @escaping () -> Void) -> some View {
        let tint = c == nil ? Color.soft : c.tint
        return Button(action: act) {
            VStack(spacing: 8) {
                Image(systemName: c?.icon ?? "plus").font(.system(size: 22, weight: .semibold)).foregroundStyle(best ? .white : tint).frame(height: 26)
                Text(c?.name ?? "جديد").font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(best ? .white : Color.ink)
            }
            .frame(maxWidth: .infinity, minHeight: 84).background(best ? Color.solid : Color.card, in: .rect(cornerRadius: 16))
        }
        .buttonStyle(.plain).accessibilityLabel(c?.name ?? "تصنيف جديد")
    }

    private func choose(_ old: Txn, _ c: UUID) {
        var t = old
        if t.fils == 0 { guard let m = Parse.money(amount) else { missing = true; typing = true; return }; t.fils = m.fils }
        if !note.isEmpty { t.note = note }
        if t.source == "test" { store.classify(t.id, c); store.picking = nil; return }
        t.cat = c; store.put(t); Notifier.clear(t.id)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        next()
    }
    private func next() { amount = ""; note = ""; missing = false; store.picking = store.pending.first { !skipped.contains($0.id) }?.id }
}

/// اختيار بالأزرار بدل القوائم المنبثقة (تنعكس حروفها على جهازه)
struct Chips<T: Hashable>: View {
    let items: [(T, String)]
    @Binding var pick: T
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(items, id: \.0) { v, n in
                    Button { pick = v } label: {
                        Text(n).font(.subheadline.weight(.semibold)).padding(.horizontal, 14).frame(minHeight: 40)
                            .foregroundStyle(pick == v ? .white : Color.ink).background(pick == v ? Color.solid : Color.card, in: .capsule)
                    }.buttonStyle(.plain).accessibilityAddTraits(pick == v ? .isSelected : [])
                }
            }
        }.scrollClipDisabled()
    }
}

struct EditTxn: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    let t: Txn?
    @State private var amount = ""
    @State private var merchant = ""
    @State private var note = ""
    @State private var at = Date()
    @State private var card: UUID?
    @State private var cat: UUID?
    @State private var sure = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    field("المبلغ بالدرهم") { TextField("0", text: $amount).keyboardType(.decimalPad).font(.system(size: 30, weight: .bold)) }
                    if let o = t?.orig, let c = t?.cur {
                        Text("المبلغ الأصلي \(Fmt.money(o)) \(c)، والمبلغ بالدرهم تقريبي. عدّله من كشف البنك.").font(.footnote).foregroundStyle(Color.soft)
                    }
                    field("المتجر") { TextField("اسم المتجر", text: $merchant) }
                    Text("البطاقة").font(.headline)
                    if store.cards.isEmpty { Text("ستُضاف بطاقة باسم «نقدي»").font(.footnote).foregroundStyle(Color.soft) }
                    else { Chips(items: store.cards.map { ($0.id as UUID?, $0.name) }, pick: $card) }
                    Text("التصنيف").font(.headline)
                    Chips(items: store.cats.map { ($0.id as UUID?, $0.name) }, pick: $cat)
                    DatePicker("الوقت", selection: $at, in: ...Date().addingTimeInterval(60)).panel(12)
                    field("ملاحظة") { TextField("اختياري", text: $note, axis: .vertical) }
                    MainButton(title: "حفظ", action: save).disabled(money == nil).opacity(money == nil ? 0.5 : 1)
                    if t != nil { Button("حذف العملية", role: .destructive) { sure = true }.frame(maxWidth: .infinity, minHeight: 44) }
                }.padding(18).frame(maxWidth: 560).frame(maxWidth: .infinity)
            }
            .foregroundStyle(Color.ink).background(Color.page.ignoresSafeArea())
            .navigationTitle(t == nil ? "عملية جديدة" : "تفاصيل العملية").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } } }
            .alert("حذف هذه العملية؟", isPresented: $sure) {
                Button("حذف", role: .destructive) { if let t { store.delete(t) }; dismiss() }
                Button("إلغاء", role: .cancel) {}
            }
        }
        .onAppear {
            card = t?.card ?? store.cards.first?.id; cat = t?.cat
            if let t { amount = t.fils > 0 ? Fmt.money(t.fils) : ""; merchant = t.merchant; note = t.note; at = t.at }
        }
    }
    private var money: Parse.Money? { Parse.money(amount) }
    private func field<V: View>(_ n: String, @ViewBuilder _ v: () -> V) -> some View {
        VStack(alignment: .leading, spacing: 6) { Text(n).font(.headline); v().padding(12).background(Color.card, in: .rect(cornerRadius: 14)) }
    }
    private func save() {
        guard let m = money else { return }
        if card == nil { let c = Card(name: "نقدي", color: 5); store.put(c); card = c.id }
        var x = t ?? Txn(fils: 0, merchant: "", card: card!, source: "manual")
        x.fils = m.fils; x.merchant = merchant; x.note = note; x.at = at; x.card = card!; x.cat = cat
        store.put(x); Notifier.clear(x.id); dismiss()
    }
}

struct EditCard: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @State var c: Card
    @State private var limit = ""
    @State private var into: UUID?
    @State private var askMerge = false
    @State private var askDelete = false

    var body: some View {
        NavigationStack {
            Form {
                looks
                more
            }
            .navigationTitle("البطاقة").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") { c.limit = Parse.money(limit)?.fils ?? 0; store.put(c); dismiss() }.disabled(c.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .alert("دمج البطاقتين؟", isPresented: $askMerge) { Button("ادمج") { if let into { store.merge(c, into: into) }; dismiss() }; Button("إلغاء", role: .cancel) {} } message: { Text("لا يمكن فصلهما بعد الدمج.") }
            .alert("حذف البطاقة؟", isPresented: $askDelete) { Button("حذف", role: .destructive) { store.deleteCard(c); dismiss() }; Button("إلغاء", role: .cancel) {} } message: { Text("تُحذف معها \(Fmt.ops(store.txns.filter { $0.card == c.id }.count)) نهائياً.") }
        }
        .onAppear { limit = c.limit > 0 ? Fmt.money(c.limit) : "" }
    }
}

extension EditCard {
    @ViewBuilder private var looks: some View {
                Section("الاسم والهدف") { TextField("اسم البطاقة", text: $c.name); TextField("هدفها، مثل: البقالة اليومية", text: $c.purpose) }
                Section("اللون") {
                    HStack(spacing: 6) {
                        ForEach(Palette.cards.indices, id: \.self) { i in
                            Button { c.color = i } label: {
                                Circle().fill(Palette.card(i)).frame(width: 32, height: 32)
                                    .overlay { if c.color == i { Image(systemName: "checkmark").font(.footnote.bold()).foregroundStyle(.white) } }.frame(maxWidth: .infinity, minHeight: 44)
                            }.buttonStyle(.plain).accessibilityLabel("لون \(i + 1)")
                        }
                    }
                }
    }
    @ViewBuilder private var more: some View {
                Section { TextField("بلا حد", text: $limit).keyboardType(.decimalPad) } header: { Text("الحد الشهري بالدرهم") } footer: { Text("ينبهك التطبيق عند 80% وعند تجاوزه.") }
                if !c.aliases.isEmpty { Section { ForEach(c.aliases, id: \.self) { Text($0) } } header: { Text("تُعرف من") } footer: { Text("اسمها في المحفظة، وآخر 4 أرقام من رسائل البنك.") } }
                if store.cards.count > 1 && store.card(c.id) != nil {
                    Section { ForEach(store.cards.filter { $0.id != c.id }) { o in Button("ادمجها مع \(o.name)") { into = o.id; askMerge = true } } } header: { Text("بطاقة مكررة؟") } footer: { Text("تنتقل كل عملياتها إلى البطاقة الأخرى.") }
                }
                if store.card(c.id) != nil { Section { Button("حذف البطاقة وعملياتها", role: .destructive) { askDelete = true } } }
    }
}

struct EditCat: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    let c: Cat?
    @State private var name = ""
    @State private var icon = "bag.fill"
    @State private var color = 0
    @State private var askDelete = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 12) {
                        Image(systemName: icon).font(.title2).foregroundStyle(.white).frame(width: 54, height: 54).background(Palette.cat(color), in: .rect(cornerRadius: 14))
                        TextField("اسم التصنيف", text: $name).font(.title3.weight(.semibold)).padding(14).background(Color.card, in: .rect(cornerRadius: 14))
                    }
                    colors
                    symbols
                    if c != nil { Button("حذف التصنيف", role: .destructive) { askDelete = true }.frame(maxWidth: .infinity, minHeight: 44) }
                }.padding(18)
            }
            .foregroundStyle(Color.ink).background(Color.page.ignoresSafeArea())
            .navigationTitle(c == nil ? "تصنيف جديد" : "تعديل التصنيف").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") { store.put(Cat(id: c?.id ?? UUID(), name: name.trimmingCharacters(in: .whitespaces), icon: icon, color: color)); dismiss() }.disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .alert("حذف التصنيف؟", isPresented: $askDelete) { Button("حذف", role: .destructive) { if let c { store.deleteCat(c) }; dismiss() }; Button("إلغاء", role: .cancel) {} } message: { Text("عملياته تبقى وترجع بلا تصنيف.") }
        }
        .onAppear { if let c { name = c.name; icon = c.icon; color = c.color } }
    }
    private var colors: some View {
                    grid(Array(Palette.cats.indices), 6) { i in
                        Button { color = i } label: { Circle().fill(Palette.cat(i)).frame(width: 34, height: 34).overlay { if color == i { Image(systemName: "checkmark").font(.footnote.bold()).foregroundStyle(.white) } }.frame(maxWidth: .infinity, minHeight: 44) }
                            .buttonStyle(.plain).accessibilityLabel("لون \(i + 1)")
                    }.panel(10)
    }
    private var symbols: some View {
                    grid(Array(Defaults.icons.indices), 6) { i in
                        let on = icon == Defaults.icons[i]
                        Button { icon = Defaults.icons[i] } label: {
                            Image(systemName: Defaults.icons[i]).font(.system(size: 18)).foregroundStyle(on ? .white : Color.ink).frame(width: 44, height: 44)
                                .background(on ? Palette.cat(color) : .clear, in: .rect(cornerRadius: 11)).frame(maxWidth: .infinity)
                        }.buttonStyle(.plain)
                    }.panel(10)
    }
    private func grid<V: View>(_ a: [Int], _ n: Int, @ViewBuilder _ v: @escaping (Int) -> V) -> some View {
        VStack(spacing: 6) { ForEach(Array(stride(from: 0, to: a.count, by: n)), id: \.self) { r in HStack(spacing: 4) { ForEach(a[r..<min(r + n, a.count)], id: \.self) { v($0) } } } }
    }
}
