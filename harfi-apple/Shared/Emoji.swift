import UIKit

struct EmojiItem: Codable {
    let e, k: String
    let v: Double
    let a: String
    let s: [String]?
}
final class Emoji {
    struct Group: Codable { let icon, name: String; let items: [EmojiItem] }
    private struct File: Codable { let groups: [Group]; let words: [String: String] }
    static let shared = Emoji()
    let groups: [Group]
    private let words: [String: String]

    private init() {
        let f = try? JSONDecoder().decode(File.self, from: Res.data("emoji", "json"))
        // لا نعرض ما لا يعرفه نظام الجهاز
        let max: Double = {
            if #available(iOS 26.4, *) { return 17 }
            if #available(iOS 18.4, *) { return 16 }
            if #available(iOS 17.4, *) { return 15.1 }
            return 15
        }()
        groups = (f?.groups ?? []).map { Group(icon: $0.icon, name: $0.name, items: $0.items.filter { $0.v <= max }) }
        words = f?.words ?? [:]
    }
    func forWord(_ w: String) -> String? { words[w] }

    func search(_ q: String) -> [String] {
        let t = Emoji.norm(q).split(separator: " ").map(String.init)
        guard !t.isEmpty else { return recent }
        var x: [String] = [], a: [String] = [], b: [String] = []
        for g in groups {
            for i in g.items {
                let k = " " + Emoji.norm(i.k) + " "
                if t.allSatisfy({ k.contains(" \($0) ") || k.contains(" ال\($0) ") }) { x.append(i.e) }
                else if t.allSatisfy({ k.contains(" " + $0) || k.contains(" ال" + $0) }) { a.append(i.e) } else if t.allSatisfy({ k.contains($0) }) { b.append(i.e) }
            }
        }
        return Array((x + a + b).prefix(40))
    }
    static func norm(_ s: String) -> String {
        var o = ""
        for c in s.lowercased() { o.append("أإآ".contains(c) ? "ا" : c == "ة" ? "ه" : c == "ى" ? "ي" : c) }
        return o
    }

    var recent: [String] { UserDefaults.standard.stringArray(forKey: "emojiRecent") ?? ["❤️", "😂", "🌹", "👍", "🙏", "😍", "🤲", "🎉"] }
    func used(_ e: String) {
        var r = recent.filter { $0 != e }
        r.insert(e, at: 0)
        UserDefaults.standard.set(Array(r.prefix(32)), forKey: "emojiRecent")
    }
}
final class EmojiSearch {
    var query = ""
    var gifs = false   // بحث الصور المتحركة: النتائج تظهر في لوحتها بعد زر البحث
    var hint: String { !gifs ? "ابحث عن إيموجي" : Klipy.key == nil ? "ابحث: ضحك، قلب، مبروك" : "ابحث في KLIPY" }
    func results() -> [String] { gifs ? [] : Emoji.shared.search(query) }
    func used(_ e: String) { Emoji.shared.used(e) }
}

final class EmojiPanel: Panel, UICollectionViewDataSource, UICollectionViewDelegate {
    private let layout = UICollectionViewFlowLayout()
    private lazy var grid = UICollectionView(frame: .zero, collectionViewLayout: layout)
    private var tabs: [UIButton] = []
    private let recents = Emoji.shared.recent
    private var tab = 0

    init(core: KeyboardCore) {
        super.init(core: core, title: "")
        layout.scrollDirection = .horizontal
        layout.minimumLineSpacing = 0
        layout.minimumInteritemSpacing = 0
        layout.sectionInset = UIEdgeInsets(top: 0, left: 4, bottom: 0, right: 12)
        grid.dataSource = self
        grid.delegate = self
        grid.backgroundColor = .clear
        grid.showsHorizontalScrollIndicator = false
        grid.semanticContentAttribute = .forceLeftToRight
        grid.register(EmojiCell.self, forCellWithReuseIdentifier: "e")
        grid.accessibilityIdentifier = "emojiGrid"
        body.addSubview(grid)
        for (i, n) in (["clock"] + Emoji.shared.groups.map(\.icon)).enumerated() {
            let b = UIButton(type: .system)
            b.setImage(UIImage(systemName: n, withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .medium)), for: .normal)
            b.accessibilityLabel = i == 0 ? "الأخيرة" : Emoji.shared.groups[i - 1].name
            b.addAction(UIAction { [weak self] _ in self?.go(i) }, for: .touchUpInside)
            tabs.append(b)
            body.addSubview(b)
        }
        addPages(selected: 0)
        addHeaderButton("magnifyingglass", "بحث") { [weak core] in core?.beginSearch() }
        grid.addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(skins(_:))))
    }
    required init?(coder: NSCoder) { fatalError() }

    private func go(_ i: Int) {
        tab = i
        guard grid.numberOfItems(inSection: i) > 0 else { return }
        grid.layoutIfNeeded()
        if let a = layout.layoutAttributesForItem(at: IndexPath(item: 0, section: i)) {
            grid.setContentOffset(CGPoint(x: min(max(0, a.frame.minX - 4), max(0, grid.contentSize.width - grid.bounds.width)), y: 0), animated: false)
        }
        paint()
    }
    private func paint() {
        guard let core else { return }
        for (i, b) in tabs.enumerated() { b.tintColor = i == tab ? core.theme.accent(core.cfg) : core.theme.sub.withAlphaComponent(0.75) }
    }
    override func restyle() { super.restyle(); paint(); grid.reloadData() }

    override func layoutSubviews() {
        super.layoutSubviews()
        let h = body.bounds.height, th: CGFloat = 34
        grid.frame = CGRect(x: 0, y: 0, width: body.bounds.width, height: h - th)
        let rows = max(3, floor((h - th) / 44)), s = (h - th) / rows
        if layout.itemSize != CGSize(width: s, height: s - 0.01) { layout.itemSize = CGSize(width: s, height: s - 0.01); layout.invalidateLayout() }
        let w = body.bounds.width / CGFloat(tabs.count)
        for (i, b) in tabs.enumerated() { b.frame = CGRect(x: CGFloat(i) * w, y: h - th, width: w, height: th) }
    }

    func numberOfSections(in c: UICollectionView) -> Int { Emoji.shared.groups.count + 1 }
    func collectionView(_ c: UICollectionView, numberOfItemsInSection s: Int) -> Int { s == 0 ? recents.count : Emoji.shared.groups[s - 1].items.count }
    private func at(_ p: IndexPath) -> (String, [String]) {
        if p.section == 0 { return (recents[p.item], []) }
        let i = Emoji.shared.groups[p.section - 1].items[p.item]
        return (tone(i), i.s ?? [])
    }
    /// آخر درجة بشرة اختارها المستخدم
    private func tone(_ i: EmojiItem) -> String {
        guard let s = i.s, let n = UserDefaults.standard.object(forKey: "tone") as? Int, s.indices.contains(n) else { return i.e }
        return s[n]
    }
    func collectionView(_ c: UICollectionView, cellForItemAt p: IndexPath) -> UICollectionViewCell {
        let cell = c.dequeueReusableCell(withReuseIdentifier: "e", for: p) as! EmojiCell
        cell.label.text = at(p).0
        return cell
    }
    func collectionView(_ c: UICollectionView, didSelectItemAt p: IndexPath) {
        let e = at(p).0
        core?.keysFeedback()
        core?.insertPlain(e)
        Emoji.shared.used(e)
    }
    func scrollViewDidScroll(_ s: UIScrollView) {
        if let p = grid.indexPathForItem(at: CGPoint(x: s.contentOffset.x + 30, y: 20)), p.section != tab { tab = p.section; paint() }
    }

    @objc private func skins(_ g: UILongPressGestureRecognizer) {
        guard g.state == .began, let p = grid.indexPathForItem(at: g.location(in: grid)), p.section > 0, let core else { return }
        let i = Emoji.shared.groups[p.section - 1].items[p.item]
        guard let s = i.s, let cell = grid.cellForItem(at: p) else { return }
        core.keysFeedback()
        let all = [i.e] + s, w: CGFloat = 44
        let box = UIView(frame: CGRect(x: 0, y: 0, width: CGFloat(all.count) * w + 8, height: 50))
        box.backgroundColor = core.theme.pressed
        box.layer.cornerRadius = 12
        for (n, e) in all.enumerated() {
            let b = UIButton(frame: CGRect(x: 4 + CGFloat(n) * w, y: 3, width: w, height: 44))
            b.setTitle(e, for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: 28)
            b.addAction(UIAction { [weak self, weak box] _ in
                UserDefaults.standard.set(n - 1, forKey: "tone")
                self?.core?.insertPlain(e)
                Emoji.shared.used(e)
                box?.superview?.removeFromSuperview()
                self?.grid.reloadData()
            }, for: .touchUpInside)
            box.addSubview(b)
        }
        let f = cell.convert(cell.bounds, to: self)
        box.frame.origin = CGPoint(x: min(max(4, f.midX - box.bounds.width / 2), bounds.width - box.bounds.width - 4), y: max(2, f.minY - 54))
        let shade = UIControl(frame: bounds)
        shade.addAction(UIAction { [weak shade] _ in shade?.removeFromSuperview() }, for: .touchDown)
        shade.addSubview(box)
        addSubview(shade)
    }
}
private final class EmojiCell: UICollectionViewCell {
    let label = UILabel()
    override init(frame: CGRect) {
        super.init(frame: frame)
        label.font = .systemFont(ofSize: 30)
        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        contentView.addSubview(label)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() { super.layoutSubviews(); label.frame = contentView.bounds }
}
