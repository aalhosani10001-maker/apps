import SwiftUI

struct ListView: View {
    @EnvironmentObject private var store: Store
    @State private var offset = 0
    @State private var search = ""
    @State private var card: UUID?
    @State private var adding = false
    var body: some View {
        let q = search.trimmingCharacters(in: .whitespaces)
        let list = store.list(store.period(offset), card: card).filter { t in
            q.isEmpty || [t.merchant, t.note, store.cat(t.cat).title, Fmt.money(t.fils)].contains { $0.localizedCaseInsensitiveContains(q) }
        }
        Screen(title: "العمليات") {
            Button { adding = true } label: { Image(systemName: "plus").font(.title3.weight(.semibold)).frame(width: 44, height: 44) }.foregroundStyle(Color.accent).accessibilityLabel("أضف عملية")
        } content: {
            PeriodBar(offset: $offset)
            HStack { Image(systemName: "magnifyingglass").foregroundStyle(Color.soft); TextField("ابحث بالمتجر أو التصنيف أو المبلغ", text: $search) }.padding(12).background(Color.card, in: .rect(cornerRadius: 14))
            if store.cards.count > 1 { Chips(items: [(nil, "كل البطاقات")] + store.cards.map { ($0.id as UUID?, $0.name) }, pick: $card) }
            if list.isEmpty { Empty(icon: "list.bullet", title: "لا توجد عمليات", text: "الدفعات الجديدة تظهر هنا مباشرة.") }
            else {
                HStack { Text(Fmt.ops(list.count)); Spacer(); Text("\(Fmt.money(Store.sum(list))) درهم").fontWeight(.semibold) }.font(.subheadline)
                DayGroups(list: list)
            }
        }
        .sheet(isPresented: $adding) { EditTxn(t: nil).environmentObject(store).arabicScreen() }
    }
}

struct ReportView: View {
    @EnvironmentObject private var store: Store
    @State private var offset = 0
    @State private var share: ShareItem?
    var body: some View {
        let p = store.period(offset), list = store.list(p)
        Screen(title: "التقرير") { EmptyView() } content: {
            PeriodBar(offset: $offset)
            if list.isEmpty { Empty(icon: "chart.bar.xaxis", title: "لا بيانات في هذه الفترة", text: "يمتلئ التقرير مع أول عملية.") } else {
                ReportBody(store: store, offset: offset)
                MainButton(title: "تصدير تقرير للطباعة") { share = Self.pdf(store, offset).map { ShareItem(url: $0) } }
                Button("تصدير جدول العمليات") { share = store.table(p).map { ShareItem(url: $0) } }.frame(maxWidth: .infinity, minHeight: 44)
            }
        }
        .sheet(item: $share) { ShareSheet(url: $0.url) }
    }

    @MainActor static func pdf(_ store: Store, _ offset: Int, to dir: URL = .temporaryDirectory) -> URL? {
        let p = store.period(offset), u = dir.appending(path: "تقرير \(p.title).pdf")
        let page = VStack(alignment: .leading, spacing: 18) {
            Text("تقرير بطاقاتي").font(.largeTitle.bold()); Text(p.title).font(.title3)
            ReportBody(store: store, offset: offset, printed: true)
        }.padding(36).frame(width: 595).background(.white).foregroundStyle(Color.ink).environment(\.colorScheme, .light).arabicScreen()
        let r = ImageRenderer(content: page)
        var ok = false
        r.render { size, draw in
            var box = CGRect(origin: .zero, size: size)
            guard let c = CGContext(u as CFURL, mediaBox: &box, nil) else { return }
            c.beginPDFPage(nil); draw(c); c.endPDFPage(); c.closePDF(); ok = true
        }
        return ok ? u : nil
    }
}

/// كل بطاقة وما صُرف منها على كل تصنيف
struct ReportBody: View {
    let store: Store, offset: Int
    var printed = false
    var body: some View {
        let list = store.list(store.period(offset)), total = Store.sum(list), all = store.shares(list)
        let before = previous
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("المجموع").font(.subheadline).foregroundStyle(Color.soft)
                Amount(fils: total, size: 34, weight: .bold)
                if before > 0 {
                    let d = total - before
                    Text(d == 0 ? "مثل الشهر الذي قبله" : "\(d > 0 ? "أكثر" : "أقل") من نفس المدة في الشهر الذي قبله بـ \(Fmt.money(abs(d))) درهم").font(.subheadline).foregroundStyle(d > 0 ? Color.warn : .accent)
                }
                SplitBar(parts: all.map { ($0.cat.tint, $0.part) }, height: 14).padding(.top, 6)
            }.panel()
            Text("كل التصنيفات").font(.title3.bold())
            VStack(spacing: 16) { ForEach(all) { ShareRow(v: $0) } }.panel()
            Text("كل بطاقة بالتفصيل").font(.title3.bold())
            ForEach(store.cards) { c in
                let mine = list.filter { $0.card == c.id }
                if !mine.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            RoundedRectangle(cornerRadius: 3).fill(Palette.card(c.color)).frame(width: 26, height: 18)
                            Text(c.name).font(.headline); Spacer(); Amount(fils: Store.sum(mine), size: 19, weight: .bold)
                        }
                        let sh = store.shares(mine)
                        SplitBar(parts: sh.map { ($0.cat.tint, $0.part) }, height: 10)
                        ForEach(sh) { v in
                            HStack {
                                Circle().fill(v.cat.tint).frame(width: 9, height: 9)
                                Text(v.cat.title); Text(Fmt.ops(v.count)).font(.footnote).foregroundStyle(Color.soft)
                                Spacer(); Text(Fmt.money(v.fils)).monospacedDigit()
                                Text("\(Int((v.part * 100).rounded()))%").foregroundStyle(Color.soft).monospacedDigit().frame(width: 46, alignment: .trailing)
                            }.font(.subheadline)
                        }
                    }.panel()
                }
            }
        }
    }
    /// الشهر الجاري يُقارن بنفس عدد الأيام لا بشهر كامل
    private var previous: Int {
        let p = store.period(offset), q = store.period(offset - 1)
        let end = offset == 0 ? min(q.end, q.start.addingTimeInterval(Date().timeIntervalSince(p.start))) : q.end
        return Store.sum(store.list(Period(start: q.start, end: end, title: "")))
    }
}
