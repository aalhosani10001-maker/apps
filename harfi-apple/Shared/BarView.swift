import UIKit

/// شريط الكلمات: زر الأدوات على الجنب وثلاث خانات
final class BarView: UIView {
    var onPick: ((Guess) -> Void)?
    var onTools: (() -> Void)?
    var onCancelSearch: (() -> Void)?
    private let tools = UIButton(type: .system)
    private var slots: [UIButton] = []
    private var lines: [UIView] = []
    private let query = UILabel()
    private var items: [Guess] = []
    private var results: [String] = []
    private var searching = false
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
        for _ in 0..<2 { let v = UIView(); lines.append(v); addSubview(v) }
        query.textAlignment = .natural
        addSubview(query)
    }
    required init?(coder: NSCoder) { fatalError() }

    func style(_ t: Theme, _ c: Config) {
        theme = t; cfg = c
        tools.tintColor = t.text
        lines.forEach { $0.backgroundColor = t.sub.withAlphaComponent(0.3) }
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
    func search(_ q: String, _ r: [String]) {
        searching = true
        results = Array(r.prefix(6))
        query.text = q.isEmpty ? "ابحث عن إيموجي" : q
        query.alpha = q.isEmpty ? 0.5 : 1
        paint()
    }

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
            b.setTitleColor(g.correction ? theme.text : theme.text.withAlphaComponent(0.86), for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: g.emoji ? 24 : 17, weight: g.correction ? .bold : .regular)
            b.backgroundColor = g.correction ? theme.key : .clear
            b.layer.cornerRadius = 10
        }
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let h = bounds.height
        tools.frame = CGRect(x: 2, y: 0, width: 44, height: h)
        let x0: CGFloat = 48, w = bounds.width - x0 - 6
        if searching {
            query.frame = CGRect(x: x0, y: 0, width: w * 0.36, height: h)
            let c = (w * 0.64) / 6
            for i in 0..<8 { slots[i].frame = CGRect(x: x0 + w * 0.36 + CGFloat(i) * c, y: 2, width: c, height: h - 4) }
            lines.forEach { $0.isHidden = true }
            return
        }
        let n = max(1, items.count), c = w / CGFloat(n)
        for i in 0..<8 { slots[i].frame = CGRect(x: x0 + CGFloat(i) * c + 2, y: 5, width: c - 4, height: h - 10) }
        for (i, l) in lines.enumerated() {
            l.isHidden = i >= n - 1
            l.frame = CGRect(x: x0 + CGFloat(i + 1) * c - 0.5, y: h * 0.3, width: 1, height: h * 0.4)
        }
    }
}
