import UIKit

/// أساس كل لوحة: رأس فيه رجوع وعنوان وحذف، وتحته المحتوى
class Panel: UIView {
    weak var core: KeyboardCore?
    let body = UIView()
    private let back = UIButton(type: .system), del = UIButton(type: .system)
    private let name = UILabel()
    private var extra: [UIButton] = []
    private var pages: [UIButton] = []
    private var page = 0
    private var timer: Timer?

    init(core: KeyboardCore, title: String) {
        self.core = core
        super.init(frame: .zero)
        semanticContentAttribute = .forceLeftToRight
        name.text = title
        name.font = .systemFont(ofSize: 16, weight: .semibold)
        name.textAlignment = .center
        icon(back, "keyboard", "رجوع إلى الحروف")
        back.accessibilityIdentifier = "panelBack"
        back.addAction(UIAction { [weak self] _ in self?.core?.keysFeedback(); self?.core?.closePanel() }, for: .touchUpInside)
        icon(del, "delete.left", "حذف")
        del.addAction(UIAction { [weak self] _ in self?.wipe() }, for: .touchDown)
        del.addAction(UIAction { [weak self] _ in self?.timer?.invalidate() }, for: [.touchUpInside, .touchUpOutside, .touchCancel])
        [body, name, back, del].forEach(addSubview)
    }
    required init?(coder: NSCoder) { fatalError() }

    private func wipe() {
        core?.keysFeedback()
        core?.deletePlain()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: false) { [weak self] _ in
            self?.timer = Timer.scheduledTimer(withTimeInterval: 0.09, repeats: true) { [weak self] _ in self?.core?.deletePlain() }
        }
    }
    override func willMove(toWindow w: UIWindow?) { super.willMove(toWindow: w); if w == nil { timer?.invalidate() } }

    func icon(_ b: UIButton, _ n: String, _ label: String) {
        b.setImage(UIImage(systemName: n, withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .medium)), for: .normal)
        b.accessibilityLabel = label
    }
    func addHeaderButton(_ n: String, _ label: String, _ act: @escaping () -> Void) {
        let b = UIButton(type: .system)
        icon(b, n, label)
        b.addAction(UIAction { _ in act() }, for: .touchUpInside)
        extra.append(b)
        addSubview(b)
    }
    /// التنقل بين صفحة الإيموجي وصفحة الصور المتحركة
    func addPages(selected: Int) {
        page = selected
        for (i, t) in ["إيموجي", "متحركة"].enumerated() {
            let b = UIButton(type: .custom)
            b.setTitle(t, for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: 14, weight: .medium)
            b.accessibilityIdentifier = "page\(i)"
            b.addAction(UIAction { [weak self] _ in
                guard let self, let core = self.core, i != self.page else { return }
                core.keysFeedback()
                core.open(i == 0 ? EmojiPanel(core: core) : GifPanel(core: core))
            }, for: .touchUpInside)
            pages.append(b)
            addSubview(b)
        }
    }
    func restyle() {
        guard let core else { return }
        for (i, b) in pages.enumerated() {
            b.backgroundColor = i == page ? core.theme.accent(core.cfg) : core.theme.special
            b.setTitleColor(i == page ? core.theme.onAccent(core.cfg) : core.theme.text, for: .normal)
        }
        backgroundColor = core.theme.bg
        name.textColor = core.theme.text
        ([back, del] + extra).forEach { $0.tintColor = core.theme.text }
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        let h: CGFloat = 42
        back.frame = CGRect(x: 2, y: 0, width: 48, height: h)
        del.frame = CGRect(x: bounds.width - 50, y: 0, width: 48, height: h)
        for (i, b) in extra.enumerated() { b.frame = CGRect(x: bounds.width - 98 - CGFloat(i) * 46, y: 0, width: 46, height: h) }
        let pw = min(84, (bounds.width - 160) / 2), px = (bounds.width - 98 + 52) / 2
        for (i, b) in pages.enumerated() {   // الإيموجي على اليمين
            b.frame = CGRect(x: px + (i == 0 ? 3 : -pw - 3), y: 5, width: pw, height: 32)
            b.layer.cornerRadius = 16
        }
        name.frame = CGRect(x: 100, y: 0, width: bounds.width - 200, height: h)
        body.frame = CGRect(x: 0, y: h, width: bounds.width, height: bounds.height - h - 2)
    }
}

// MARK: الأدوات
final class ToolsPanel: Panel {
    private var tiles: [UIButton] = []

    init(core: KeyboardCore) {
        super.init(core: core, title: "الأدوات")
        let one = core.cfg.oneHand
        func go(_ make: @escaping (KeyboardCore) -> Panel) -> () -> Void {
            { [weak core] in if let core { core.open(make(core)) } }
        }
        let list: [(String, String, () -> Void)] = [
            ("doc.on.clipboard", "الحافظة", go { ClipPanel(core: $0) }),
            ("text.bubble", "ردود جاهزة", go { ReplyPanel(core: $0) }),
            ("wand.and.stars", "تحسين الكلام", go { ImprovePanel(core: $0) }),
            ("textformat.alt", "زخرفة", go { StylePanel(core: $0) }),
            ("arrow.left.and.right.text.vertical", "المؤشر", go { EditPanel(core: $0) }),
            ("face.smiling", "إيموجي", go { EmojiPanel(core: $0) }),
            (one == "right" ? "keyboard.onehanded.left" : one == "left" ? "keyboard" : "keyboard.onehanded.right", one == "right" ? "يد يسرى" : one == "left" ? "بالعرض الكامل" : "يد يمنى", { [weak core] in
                core?.change { $0.oneHand = one == "off" ? "right" : one == "right" ? "left" : "off" }
                core?.closePanel()
            }),
            ("paintpalette", "اللون", { [weak core] in
                core?.change { c in
                    c.followSystem = false
                    let ids = Theme.all.map(\.id)
                    c.theme = ids[((ids.firstIndex(of: c.theme) ?? 0) + 1) % ids.count]
                }
            }),
            ("slider.horizontal.3", "الخواص", go { QuickPanel(core: $0) }),
            ("keyboard.chevron.compact.down", "إخفاء", { [weak core] in core?.open(nil); core?.target?.hide() }),
        ]
        for (i, t) in list.enumerated() {
            var c = UIButton.Configuration.plain()
            c.image = UIImage(systemName: t.0, withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .regular)) ?? UIImage(systemName: "square")
            c.imagePlacement = .top
            c.imagePadding = 7
            c.contentInsets = .init(top: 4, leading: 2, bottom: 4, trailing: 2)
            c.attributedTitle = AttributedString(t.1, attributes: AttributeContainer([.font: UIFont.systemFont(ofSize: 12.5, weight: .medium)]))
            c.titleLineBreakMode = .byTruncatingTail
            let b = UIButton(configuration: c)
            b.accessibilityLabel = t.1
            b.accessibilityIdentifier = "tool\(i)"
            b.addAction(UIAction { [weak core] _ in core?.keysFeedback(); t.2() }, for: .touchUpInside)
            b.layer.cornerRadius = 14
            tiles.append(b)
            body.addSubview(b)
        }
    }
    required init?(coder: NSCoder) { fatalError() }
    override func restyle() {
        super.restyle()
        guard let core else { return }
        for b in tiles { b.backgroundColor = core.theme.key; b.configuration?.baseForegroundColor = core.theme.text }
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        let cols: CGFloat = body.bounds.height < 150 ? 10 : 5, rows = CGFloat(tiles.count) / cols, g: CGFloat = 7
        let w = (body.bounds.width - g * (cols + 1)) / cols, h = min(104, (body.bounds.height - g * rows) / rows)
        let y0 = max(0, (body.bounds.height - rows * (h + g)) / 2)
        for (i, b) in tiles.enumerated() {   // من اليمين إلى اليسار
            let c = CGFloat(i % Int(cols)), r = CGFloat(i / Int(cols))
            b.frame = CGRect(x: body.bounds.width - (c + 1) * (w + g), y: y0 + r * (h + g), width: w, height: h)
        }
    }
}

// MARK: لوحات القوائم
class ListPanel: Panel, UITableViewDataSource, UITableViewDelegate {
    let table = UITableView(frame: .zero, style: .plain)
    let empty = UILabel()
    override init(core: KeyboardCore, title: String) {
        super.init(core: core, title: title)
        table.dataSource = self
        table.delegate = self
        table.backgroundColor = .clear
        table.separatorStyle = .none
        table.rowHeight = UITableView.automaticDimension
        table.estimatedRowHeight = 52
        table.semanticContentAttribute = .forceRightToLeft
        empty.numberOfLines = 0
        empty.textAlignment = .center
        empty.font = .systemFont(ofSize: 15)
        body.addSubview(table)
        body.addSubview(empty)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() {
        super.layoutSubviews()
        table.frame = body.bounds
        empty.frame = body.bounds.insetBy(dx: 30, dy: 10)
    }
    override func restyle() { super.restyle(); empty.textColor = core?.theme.sub; table.reloadData() }
    func tableView(_ t: UITableView, numberOfRowsInSection s: Int) -> Int { 0 }
    func tableView(_ t: UITableView, cellForRowAt p: IndexPath) -> UITableViewCell { UITableViewCell() }
    func tableView(_ t: UITableView, didSelectRowAt p: IndexPath) {}

    /// صف بطاقة: نص وزران اختياريان في الطرف
    func card(_ text: String, detail: String? = nil, lines: Int = 2, buttons: [(String, String, () -> Void)] = []) -> UITableViewCell {
        let cell = UITableViewCell()
        cell.backgroundColor = .clear
        cell.selectionStyle = .none
        cell.semanticContentAttribute = .forceRightToLeft
        guard let core else { return cell }
        let box = UIView()
        box.backgroundColor = core.theme.key
        box.layer.cornerRadius = 12
        let l = UILabel()
        l.numberOfLines = lines
        l.text = text
        l.font = .systemFont(ofSize: 16)
        l.textColor = core.theme.text
        l.textAlignment = TextOps.isArabic(text) ? .right : .left
        let v = UIStackView(arrangedSubviews: [l])
        v.axis = .vertical
        v.spacing = 2
        if let detail {
            let d = UILabel()
            d.text = detail
            d.font = .systemFont(ofSize: 12)
            d.textColor = core.theme.sub
            d.textAlignment = .right
            d.numberOfLines = 2
            v.addArrangedSubview(d)
        }
        let row = UIStackView(arrangedSubviews: [v])
        row.semanticContentAttribute = .forceRightToLeft
        row.alignment = .center
        row.spacing = 2
        for b in buttons {
            let x = UIButton(type: .system)
            icon(x, b.0, b.1)
            x.tintColor = core.theme.sub
            x.addAction(UIAction { _ in b.2() }, for: .touchUpInside)
            x.widthAnchor.constraint(equalToConstant: 40).isActive = true
            x.heightAnchor.constraint(equalToConstant: 40).isActive = true
            row.addArrangedSubview(x)
        }
        box.translatesAutoresizingMaskIntoConstraints = false
        row.translatesAutoresizingMaskIntoConstraints = false
        cell.contentView.addSubview(box)
        box.addSubview(row)
        NSLayoutConstraint.activate([
            box.topAnchor.constraint(equalTo: cell.contentView.topAnchor, constant: 3),
            box.bottomAnchor.constraint(equalTo: cell.contentView.bottomAnchor, constant: -3),
            box.leadingAnchor.constraint(equalTo: cell.contentView.leadingAnchor, constant: 7),
            box.trailingAnchor.constraint(equalTo: cell.contentView.trailingAnchor, constant: -7),
            row.topAnchor.constraint(equalTo: box.topAnchor, constant: 7),
            row.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -7),
            row.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 13),
            row.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: buttons.isEmpty ? -13 : -4),
            row.heightAnchor.constraint(greaterThanOrEqualToConstant: 32),
        ])
        return cell
    }
}

final class ClipPanel: ListPanel {
    init(core: KeyboardCore) {
        super.init(core: core, title: "الحافظة")
        addHeaderButton("plus", "حفظ المنسوخ الآن") { [weak self] in self?.core?.capture(force: true); self?.refresh() }
        core.capture(force: false)
        refresh()
    }
    required init?(coder: NSCoder) { fatalError() }
    private func refresh() {
        guard let core else { return }
        empty.text = !core.cfg.clipboard ? "الحافظة متوقفة. شغّلها من الخواص."
            : !(core.target?.fullAccess ?? false) ? "فعّل «السماح بالوصول الكامل» من إعدادات الآيفون حتى تعمل الحافظة."
            : "انسخ أي نص ثم اضغط علامة الزائد ليُحفظ هنا."
        empty.isHidden = !core.clips.items.isEmpty
        table.reloadData()
    }
    override func tableView(_ t: UITableView, numberOfRowsInSection s: Int) -> Int { core?.clips.items.count ?? 0 }
    override func tableView(_ t: UITableView, cellForRowAt p: IndexPath) -> UITableViewCell {
        guard let core, core.clips.items.indices.contains(p.row) else { return UITableViewCell() }
        let i = core.clips.items[p.row]
        return card(i.text, buttons: [
            (i.pinned ? "pin.fill" : "pin", i.pinned ? "إلغاء التثبيت" : "تثبيت", { [weak self] in
                self?.core?.saveClips { l in if let n = l.firstIndex(where: { $0.text == i.text }) { l[n].pinned.toggle() } }
                self?.refresh()
            }),
            ("trash", "حذف", { [weak self] in self?.core?.saveClips { $0.removeAll { $0.text == i.text } }; self?.refresh() }),
        ])
    }
    override func tableView(_ t: UITableView, didSelectRowAt p: IndexPath) {
        guard let core, core.clips.items.indices.contains(p.row) else { return }
        core.keysFeedback()
        core.insertPlain(core.clips.items[p.row].text)
    }
}

final class ReplyPanel: ListPanel {
    init(core: KeyboardCore) {
        super.init(core: core, title: "ردود جاهزة")
        empty.text = "أضف ردودك من تطبيق حرفي، صفحة النصوص."
        empty.isHidden = !core.cfg.replies.isEmpty
    }
    required init?(coder: NSCoder) { fatalError() }
    override func tableView(_ t: UITableView, numberOfRowsInSection s: Int) -> Int { core?.cfg.replies.count ?? 0 }
    override func tableView(_ t: UITableView, cellForRowAt p: IndexPath) -> UITableViewCell { card(core?.cfg.replies[p.row] ?? "") }
    override func tableView(_ t: UITableView, didSelectRowAt p: IndexPath) {
        guard let core else { return }
        core.keysFeedback()
        core.insertPlain(core.cfg.replies[p.row])
        core.closePanel()
    }
}

/// النص الذي تعمل عليه اللوحات: السطر الحالي قبل المؤشر، أو المحدد
private func working(_ core: KeyboardCore) -> String {
    let s = core.target?.selected ?? ""
    if !s.isEmpty { return s }
    return String(core.text.split(separator: "\n", omittingEmptySubsequences: false).last ?? "").trimmingCharacters(in: .whitespaces)
}
private func putBack(_ core: KeyboardCore, _ new: String) {
    if !(core.target?.selected ?? "").isEmpty { core.insertPlain(new); return }
    let line = String(core.text.split(separator: "\n", omittingEmptySubsequences: false).last ?? "")
    core.replaceTail(line, with: new)
}

final class StylePanel: ListPanel {
    private let source: String
    private let items: [(String, String)]
    init(core: KeyboardCore) {
        source = working(core)
        let sample = source.isEmpty ? "حرفي Harfi" : source
        items = TextOps.styles.map { ($0.name, $0.make(sample)) }.filter { $0.1 != sample }
        super.init(core: core, title: "زخرفة")
        empty.isHidden = true
    }
    required init?(coder: NSCoder) { fatalError() }
    override func tableView(_ t: UITableView, numberOfRowsInSection s: Int) -> Int { items.count }
    override func tableView(_ t: UITableView, cellForRowAt p: IndexPath) -> UITableViewCell { card(items[p.row].1, detail: items[p.row].0, lines: 1) }
    override func tableView(_ t: UITableView, didSelectRowAt p: IndexPath) {
        guard let core else { return }
        core.keysFeedback()
        if !source.isEmpty { putBack(core, items[p.row].1) }
        core.closePanel()
    }
}

final class ImprovePanel: ListPanel {
    private let source: String
    private var options: [(String, String)] = []
    init(core: KeyboardCore) {
        source = working(core)
        super.init(core: core, title: "تحسين الكلام")
        if source.isEmpty { empty.text = "اكتب جملتك أولاً ثم ارجع هنا."; return }
        let better = TextOps.improve(source, engine: .shared)
        empty.isHidden = true
        options = better == source ? [("جملتك سليمة، لا يوجد ما يُصلح", source)] : [("إملاء وعلامات ترقيم", better)]
        guard TextOps.smartAvailable else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            for (n, f) in [("بذكاء الجهاز", false), ("صياغة رسمية", true)] {
                if let t = await TextOps.smart(source, formal: f), !options.contains(where: { $0.1 == t }) { options.append((n, t)); table.reloadData() }
            }
        }
    }
    required init?(coder: NSCoder) { fatalError() }
    override func tableView(_ t: UITableView, numberOfRowsInSection s: Int) -> Int { options.count }
    override func tableView(_ t: UITableView, cellForRowAt p: IndexPath) -> UITableViewCell { card(options[p.row].1, detail: options[p.row].0, lines: 0) }
    override func tableView(_ t: UITableView, didSelectRowAt p: IndexPath) {
        guard let core else { return }
        core.keysFeedback()
        if options[p.row].1 != source { putBack(core, options[p.row].1) }
        core.closePanel()
    }
}

final class QuickPanel: ListPanel {
    private let items = Config.groups.flatMap(\.items)
    init(core: KeyboardCore) { super.init(core: core, title: "الخواص"); empty.isHidden = true }
    required init?(coder: NSCoder) { fatalError() }
    override func tableView(_ t: UITableView, numberOfRowsInSection s: Int) -> Int { items.count }
    override func tableView(_ t: UITableView, cellForRowAt p: IndexPath) -> UITableViewCell {
        let i = items[p.row]
        let cell = card(i.title)
        guard let core else { return cell }
        let s = UISwitch()
        s.isOn = core.cfg[keyPath: i.key]
        s.onTintColor = core.cfg.accent == "mono" ? .systemGreen : core.theme.accent(core.cfg)
        s.accessibilityLabel = i.title
        s.addAction(UIAction { [weak core] a in
            let on = (a.sender as? UISwitch)?.isOn ?? false
            core?.change { $0[keyPath: i.key] = on }
        }, for: .valueChanged)
        s.translatesAutoresizingMaskIntoConstraints = false
        cell.contentView.addSubview(s)
        NSLayoutConstraint.activate([
            s.centerYAnchor.constraint(equalTo: cell.contentView.centerYAnchor),
            s.trailingAnchor.constraint(equalTo: cell.contentView.trailingAnchor, constant: -18),
        ])
        return cell
    }
}

// MARK: المؤشر والتحرير
final class EditPanel: Panel {
    private var buttons: [UIButton] = []
    init(core: KeyboardCore) {
        super.init(core: core, title: "المؤشر")
        let acts: [(String, String, (KeyboardCore) -> Void)] = [
            ("arrow.left", "حرف يساراً", { $0.keysCursor(-1) }),
            ("arrow.right", "حرف يميناً", { $0.keysCursor(1) }),
            ("arrow.left.to.line", "كلمة يساراً", { EditPanel.jump($0, left: true) }),
            ("arrow.right.to.line", "كلمة يميناً", { EditPanel.jump($0, left: false) }),
            ("doc.on.doc", "نسخ المحدد", { c in
                let s = c.target?.selected ?? ""
                let t = s.isEmpty ? working(c) : s
                if !t.isEmpty, c.target?.fullAccess ?? false { UIPasteboard.general.string = t }
            }),
            ("doc.on.clipboard", "لصق", { c in if c.target?.fullAccess ?? false, let s = UIPasteboard.general.string { c.insertPlain(s) } }),
            ("return", "سطر جديد", { $0.insertPlain("\n") }),
            ("trash", "مسح السطر", { c in putBack(c, "") }),
        ]
        for a in acts {
            var c = UIButton.Configuration.plain()
            c.image = UIImage(systemName: a.0, withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .medium))
            c.imagePlacement = .top
            c.imagePadding = 7
            c.attributedTitle = AttributedString(a.1, attributes: AttributeContainer([.font: UIFont.systemFont(ofSize: 12.5, weight: .medium)]))
            let b = UIButton(configuration: c)
            b.accessibilityLabel = a.1
            b.layer.cornerRadius = 14
            b.addAction(UIAction { [weak core] _ in guard let core else { return }; core.keysFeedback(); a.2(core) }, for: .touchDown)
            buttons.append(b)
            body.addSubview(b)
        }
    }
    required init?(coder: NSCoder) { fatalError() }
    private static func jump(_ c: KeyboardCore, left: Bool) {
        let rtl = TextOps.isArabic(String(c.text.suffix(12)))
        let back = left != rtl   // يساراً في الإنجليزي = للخلف
        if back {
            let t = c.text, sp = t.reversed().prefix { $0 == " " }.count
            let w = t.dropLast(sp).reversed().prefix { !$0.isWhitespace }.count
            (0..<max(1, sp + w)).forEach { _ in c.keysCursor(rtl ? 1 : -1) }
        } else {
            let t = c.target?.after ?? "", sp = t.prefix { $0 == " " }.count
            let w = t.dropFirst(sp).prefix { !$0.isWhitespace }.count
            (0..<max(1, sp + w)).forEach { _ in c.keysCursor(rtl ? -1 : 1) }
        }
    }
    override func restyle() {
        super.restyle()
        guard let core else { return }
        for b in buttons { b.backgroundColor = core.theme.key; b.configuration?.baseForegroundColor = core.theme.text }
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        let g: CGFloat = 7, w = (body.bounds.width - g * 5) / 4, h = min(104, (body.bounds.height - g * 2) / 2)
        let y0 = max(0, (body.bounds.height - 2 * (h + g)) / 2)
        for (i, b) in buttons.enumerated() { b.frame = CGRect(x: g + CGFloat(i % 4) * (w + g), y: y0 + CGFloat(i / 4) * (h + g), width: w, height: h) }
    }
}
