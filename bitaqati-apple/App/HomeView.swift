import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var store: Store
    @State private var offset = 0
    @State private var adding = false
    @State private var path: [UUID] = ProcessInfo.processInfo.arguments.contains("-card") ? [Store.shared.cards[0].id] : []

    var body: some View {
        let p = store.period(offset), list = store.list(p)
        NavigationStack(path: $path) {
            Screen(title: "بطاقاتي") {
                Button { adding = true } label: { Image(systemName: "plus").font(.title3.weight(.semibold)).frame(width: 44, height: 44) }
                    .foregroundStyle(Color.accent).accessibilityLabel("أضف عملية")
            } content: {
                PeriodBar(offset: $offset)
                if !store.pending.isEmpty { PendingBar(count: store.pending.count) { store.picking = store.pending.first?.id } }
                VStack(alignment: .leading, spacing: 4) {
                    Text("مجموع ما دفعته").font(.subheadline).foregroundStyle(Color.soft)
                    Amount(fils: Store.sum(list), size: 40, weight: .bold)
                }.padding(.vertical, 4)
                if store.cards.isEmpty {
                    Empty(icon: "creditcard", title: "لم تصل أي دفعة بعد", text: "بعد الربط، أول دفعة تضيف بطاقتها هنا وحدها. خطوات الربط في الإعدادات.")
                }
                ForEach(store.cards) { c in
                    NavigationLink(value: c.id) { CardFace(card: c, list: list.filter { $0.card == c.id }) }.buttonStyle(.plain)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: UUID.self) { CardDetail(id: $0, offset: offset) }
        }
        .sheet(isPresented: $adding) { EditTxn(t: nil).environmentObject(store).arabicScreen() }
    }
}

struct PendingBar: View {
    let count: Int, action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack {
                Image(systemName: "tray.full.fill")
                Text("\(Fmt.ops(count)) بانتظار التصنيف").fontWeight(.semibold)
                Spacer()
                Text("صنّف").fontWeight(.bold)
            }
            .padding(16).foregroundStyle(Color.warn).background(Color.warn.opacity(0.13), in: .rect(cornerRadius: 14))
        }.buttonStyle(.plain)
    }
}

/// وجه البطاقة: أين ذهب مالها في سطرين
struct CardFace: View {
    @EnvironmentObject private var store: Store
    let card: Card, list: [Txn]
    var body: some View {
        let sh = store.shares(list), total = Store.sum(list)
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(card.name).font(.title3.bold()).lineLimit(1)
                    if !card.purpose.isEmpty { Text(card.purpose).font(.footnote).opacity(0.8).lineLimit(1) }
                }
                Spacer()
                Amount(fils: total, size: 26, weight: .bold)
            }
            if total > 0 {
                Canvas { c, s in
                    var x = s.width
                    for (i, v) in sh.enumerated() {
                        let w = s.width * v.part
                        c.fill(Path(CGRect(x: x - w, y: 0, width: max(1, w - 2), height: s.height)), with: .color(.white.opacity(max(0.22, 0.95 - Double(i) * 0.2)))); x -= w
                    }
                }
                .frame(height: 10).clipShape(.rect(cornerRadius: 3)).environment(\.layoutDirection, .leftToRight).accessibilityHidden(true)
                HStack(alignment: .top, spacing: 12) {
                    ForEach(sh.prefix(3)) { v in
                        VStack(alignment: .leading, spacing: 1) {
                            Text(v.cat.title).font(.footnote.weight(.semibold))
                            Text("\(Int((v.part * 100).rounded()))%").font(.footnote).opacity(0.8)
                        }.lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            } else { Text("لم تستخدمها في هذه الفترة").font(.subheadline).opacity(0.85) }
            if card.limit > 0 {
                Text(total > card.limit ? "تجاوزت الحد بـ \(Fmt.money(total - card.limit)) درهم" : "باقي \(Fmt.money(card.limit - total)) من حد \(Fmt.money(card.limit)) درهم").font(.footnote.weight(.semibold))
            }
        }
        .foregroundStyle(.white).padding(20).frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.card(card.color), in: .rect(cornerRadius: 22))
        .accessibilityElement(children: .combine)
    }
}

struct CardDetail: View {
    @EnvironmentObject private var store: Store
    let id: UUID
    @State var offset: Int
    @State private var only: UUID?
    @State private var none = false
    @State private var edit: Card?

    var body: some View {
        let list = store.list(store.period(offset), card: id), sh = store.shares(list)
        let shown = none ? list.filter { store.cat($0.cat) == nil } : only == nil ? list : list.filter { $0.cat == only }
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PeriodBar(offset: $offset)
                if let c = store.card(id) { CardFace(card: c, list: list) }
                if list.isEmpty {
                    Empty(icon: "creditcard", title: "لا عمليات في هذه الفترة", text: "جرّب شهراً آخر من الأعلى.")
                } else {
                    Text("وين راحت").font(.title3.bold())
                    VStack(spacing: 16) {
                        ForEach(sh) { v in
                            let on = v.cat == nil ? none : only == v.id
                            Button {
                                if v.cat == nil { none.toggle(); only = nil } else { only = on ? nil : v.id; none = false }
                            } label: { ShareRow(v: v, dim: (only != nil || none) && !on) }.buttonStyle(.plain)
                        }
                    }.panel()
                    let shops = Dictionary(grouping: list.filter { !$0.merchant.isEmpty }, by: { Parse.key($0.merchant) }).values.sorted { Store.sum($0) > Store.sum($1) }.prefix(5)
                    if !shops.isEmpty {
                        Text("أكثر المتاجر").font(.title3.bold())
                        VStack(spacing: 14) {
                            ForEach(Array(shops), id: \.first!.id) { s in
                                HStack {
                                    VStack(alignment: .leading) { Text(s[0].merchant).lineLimit(1); Text(Fmt.ops(s.count)).font(.footnote).foregroundStyle(Color.soft) }
                                    Spacer(); Amount(fils: Store.sum(s))
                                }
                            }
                        }.panel()
                    }
                    HStack {
                        Text(none ? "بلا تصنيف" : store.cat(only)?.name ?? "كل العمليات").font(.title3.bold())
                        Spacer()
                        if only != nil || none { Button("عرض الكل") { only = nil; none = false } }
                    }
                    DayGroups(list: shown, showCard: false)
                }
            }
            .padding(18).frame(maxWidth: 640).frame(maxWidth: .infinity)
        }
        .foregroundStyle(Color.ink).background(Color.page.ignoresSafeArea())
        .navigationTitle(store.card(id)?.name ?? "").navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("تعديل") { edit = store.card(id) } } }
        .sheet(item: $edit) { EditCard(c: $0).environmentObject(store).arabicScreen() }
    }
}

struct ShareRow: View {
    let v: Share
    var dim = false
    var body: some View {
        VStack(spacing: 7) {
            HStack {
                Image(systemName: v.cat.symbol).foregroundStyle(v.cat.tint).frame(width: 26)
                Text(v.cat.title).fontWeight(.medium)
                Text(Fmt.ops(v.count)).font(.footnote).foregroundStyle(Color.soft)
                Spacer()
                Amount(fils: v.fils)
                Text("\(Int((v.part * 100).rounded()))%").font(.footnote.monospacedDigit()).foregroundStyle(Color.soft).frame(width: 40, alignment: .trailing)
            }
            SplitBar(parts: [(v.cat.tint, v.part), (.clear, 1 - v.part)], height: 7)
        }
        .foregroundStyle(Color.ink).opacity(dim ? 0.4 : 1).contentShape(Rectangle())
    }
}
