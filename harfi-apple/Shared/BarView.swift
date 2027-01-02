import UIKit

/// شريط الكلمات: زر الأدوات على الجنب وثلاث خانات
final class BarView: UIView {
    var onPick: ((Guess) -> Void)?
    var onTools: (() -> Void)?
    var onCancelSearch: (() -> Void)?
    private let tools = UIButton(type: .system)
    private var slots: [UIButton] = []
    private let query = UILabel()
    private var items: [Guess] = []
    private var results: [String] = []
    private var searching = false
    var count: Int { items.count }
    private var theme = Theme.black
    private var cfg = Config()

    override init(frame: CGRect) {
        super.init(frame: frame)
        tools.accessibilityLabel = "الأدوات"
        tools.accessibilityIdentifier = "tools"
        tools.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            searching ? onCancelSearch?() : onTools?()
        }, for: .touchUpInside)
        addSubview(tools)
        for i in 0..<8 {
            let b = UIButton(type: .custom)
            b.titleLabel?.adjustsFontSizeToFitWidth = true
            b.titleLabel?.minimumScaleFactor = 0.6
            b.titleLabel?.lineBreakMode = .byTruncatingTail
            b.contentEdgeInsets = UIEdgeInsets(top: 0, left: 4, bottom: 0, right: 4)
            b.accessibilityIdentifier = "slot\(i)"
            b.addAction(UIAction { [weak self] _ in self?.tap(i) }, for: .touchUpInside)
            slots.append(b)
            addSubview(b)
        }
        query.textAlignment = .natural
        addSubview(query)
    }
    required init?(coder: NSCoder) { fatalError() }

    func style(_ t: Theme, _ c: Config) {
        theme = t; cfg = c
        tools.tintColor = t.text
        tools.backgroundColor = t.special
        query.textColor = t.text
        paint()
    }

    /// القائمة مرتبة بالأهمية: الأهم في الوسط
    func show(_ g: [Guess], rtl: Bool = false) {
        searching = false
        var row = g
        if g.count == 3 { row = [g[1], g[0], g[2]] }
        if rtl { row.reverse() }
        items = row
        paint()
    }
    func search(_ q: String, _ r: [String], hint: String) {
        searching = true
        results = Array(r.prefix(6))
        query.text = q.isEmpty ? hint : q
        query.alpha = q.isEmpty ? 0.5 : 1
        paint()
    }

    var texts: [String] { items.map(\.text) }
    func tap(text: String) { if let i = items.firstIndex(where: { $0.text == text }) { tap(i) } }
    private func tap(_ i: Int) {
        if searching { if results.indices.contains(i) { onPick?(Guess(text: results[i], cost: 0, completion: false, emoji: true)) }; return }
        if items.indices.contains(i) { onPick?(items[i]) }
    }

    private func paint() {
        tools.setImage(UIImage(systemName: searching ? "xmark" : "square.grid.2x2", withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .medium)), for: .normal)
        query.isHidden = !searching
        for (i, b) in slots.enumerated() {
            if searching {
                b.isHidden = i >= results.count
                b.backgroundColor = .clear
                if i < results.count { b.setTitle(results[i], for: .normal); b.titleLabel?.font = .systemFont(ofSize: 24); b.accessibilityLabel = results[i] }
                continue
            }
            b.isHidden = i >= items.count
            guard i < items.count else { continue }
            let g = items[i]
            b.setTitle(g.literal ? "«\(g.text)»" : g.text, for: .normal)
            b.accessibilityLabel = g.text
            b.setTitleColor(g.correction ? theme.onAccent(cfg) : theme.text.withAlphaComponent(0.9), for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: g.emoji ? 22 : 16, weight: g.correction ? .bold : .regular)
            if g.mail { b.titleLabel?.font = .systemFont(ofSize: 14, weight: .medium) }
            b.titleLabel?.lineBreakMode = g.mail ? .byTruncatingMiddle : .byTruncatingTail
            b.backgroundColor = g.correction ? theme.accent(cfg) : theme.special
        }
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let h = bounds.height
        let ph = min(34, h - 6), py = (h - ph) / 2
        tools.frame = CGRect(x: 5, y: py, width: 42, height: ph)
        tools.layer.cornerRadius = ph / 2
        let x0: CGFloat = 50, w = bounds.width - x0 - 3
        if searching {
            query.frame = CGRect(x: x0, y: 0, width: results.isEmpty ? w - 8 : w * 0.36, height: h)
            let c = (w * 0.64) / 6
            for i in 0..<8 { slots[i].frame = CGRect(x: x0 + w * 0.36 + CGFloat(i) * c, y: 2, width: c, height: h - 4) }
            return
        }
        // الإيميل أطول من الكلمة فيأخذ مساحة أكبر
        let weights = items.map { $0.mail && !$0.text.hasPrefix("@") ? CGFloat(1.9) : 1 }
        let c = w / max(1, weights.reduce(0, +))
        var x = x0
        for (i, k) in weights.enumerated() where i < slots.count {
            slots[i].frame = CGRect(x: x + 2.5, y: py, width: max(0, k * c - 5), height: ph)
            slots[i].layer.cornerRadius = ph / 2
            x += k * c
        }
    }
}
