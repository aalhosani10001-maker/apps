import UIKit

enum KeyKind: Equatable { case char, digit, symbol, shift, delete, mode, more, lang, globe, emoji, space, punct, ret }
enum Page: Equatable { case letters, sym(Int) }
enum ShiftState { case off, on, caps }

struct Key: Equatable {
    var kind: KeyKind
    var label = ""
    var value = ""
    var icon = ""
    var hint = ""          // رمز المستخدم أسفل الحرف
    var alts: [String] = []
    var frame = CGRect.zero
    var base = ""          // الحرف الأصلي لتخصيص الرمز
    var width: CGFloat = 1 // بوحدة عرض الحرف، 0 = يملأ الباقي
    var isInput: Bool { kind == .char || kind == .digit || kind == .symbol || kind == .punct }
}

protocol KeysDelegate: AnyObject {
    func keysFeedback()
    func keysTap(_ k: Key, at p: CGPoint)
    func keysAlt(_ text: String, of k: Key)
    func keysLang(_ id: String)
    func keysDelete(word: Bool)
    func keysDeleteEnded()
    func keysCursor(_ steps: Int)
    func keysGlide(_ path: [(Float, Float)])
    func keysTools()
    var keysLangMenu: [(id: String, title: String)] { get }
}

/// رسم المفاتيح ولمسها في عرض واحد: لا فراغات ميتة بين المفاتيح، ويدعم إصبعين متتابعين
final class KeysView: UIView {
    weak var delegate: KeysDelegate?
    weak var overlay: UIView?
    var cfg = Config()
    var theme = Theme.black
    var lang = Layouts.get("ar")
    var page = Page.letters
    var shift = ShiftState.off
    var retTitle = ""
    var retActive = false
    var showGlobe = false
    var glideAllowed = true
    var pitch: CGFloat = 52
    var numPitch: CGFloat = 44
    /// وضع اختيار مفتاح في التطبيق بدل الكتابة
    var onPick: ((Key) -> Void)?
    var picked = ""

    private(set) var keys: [Key] = []
    private var unit: CGFloat = 36
    private var area = CGRect.zero
    private var row0: CGFloat = 0
    private(set) var centers: [String: (Float, Float)] = [:]

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        isOpaque = false
        backgroundColor = .clear
        contentMode = .redraw
        layer.addSublayer(trail)
        trail.fillColor = nil
        trail.lineWidth = 5
        trail.lineCap = .round
        trail.lineJoin = .round
    }
    required init?(coder: NSCoder) { fatalError() }

    // MARK: التوزيع
    override func layoutSubviews() {
        super.layoutSubviews()
        rebuild()
    }

    func rebuild() {
        guard bounds.width > 40 else { return }
        area = bounds.insetBy(dx: 3, dy: 0)
        if cfg.oneHand == "right" { area = CGRect(x: bounds.width * 0.18, y: 0, width: bounds.width * 0.82 - 3, height: bounds.height) }
        if cfg.oneHand == "left" { area = CGRect(x: 3, y: 0, width: bounds.width * 0.82 - 3, height: bounds.height) }
        var out: [Key] = []
        var y: CGFloat = 0
        if cfg.numberRow {
            out += place(Layouts.digits.map { digit($0) }, y: y, h: numPitch, cols: 10)
            y += numPitch
        }
        row0 = y + pitch / 2
        switch page {
        case .letters:
            unit = area.width / CGFloat(lang.cols)
            for r in 0..<lang.rows.count {
                var row = (0..<lang.rows[r].scalarCount).map { letter(r, $0) }
                if r == 2 {
                    let side = (CGFloat(lang.cols - row.count)) / (lang.hasShift ? 2 : 1)
                    let w = lang.hasShift ? min(1.5, side) : max(1, side)
                    let del = Key(kind: .delete, label: "حذف", icon: "delete.left", width: w)
                    if lang.hasShift {
                        let gap = side - w
                        let sh = Key(kind: .shift, label: "حرف كبير", icon: shift == .off ? "shift" : shift == .on ? "shift.fill" : "capslock.fill", width: w)
                        out += placeSides(sh, row, del, gap: gap, y: y)
                        y += pitch
                        continue
                    }
                    row.append(del)
                }
                out += place(row, y: y, h: pitch, cols: CGFloat(lang.cols))
                y += pitch
            }
        case .sym(let n):
            unit = area.width / 10
            let rows = Layouts.symbols(page: n, rtl: lang.rtl, numberRow: cfg.numberRow)
            for r in 0..<3 {
                let row = rows[r].map { s in Layouts.digits.contains(s) ? digit(s) : Key(kind: .symbol, label: s, value: s, base: s) }
                if r == 2 {
                    let more = Key(kind: .more, label: n == 0 ? "#+=" : "123", width: 1.3)
                    let del = Key(kind: .delete, label: "حذف", icon: "delete.left", width: 1.3)
                    let w = (10 - 2.6 - 0.4) / CGFloat(row.count)
                    out += placeSides(more, row.map { var k = $0; k.width = w; return k }, del, gap: 0.2, y: y)
                } else { out += place(row, y: y, h: pitch, cols: 10) }
                y += pitch
            }
        }
        out += bottom(y)
        keys = out
        var c: [String: (Float, Float)] = [:]
        if page == .letters {
            for k in keys where k.kind == .char {
                let p = unitPoint(CGPoint(x: k.frame.midX, y: k.frame.midY))
                c[k.base] = p
            }
            if let s = lang.shift {
                for (r, row) in lang.rows.enumerated() { for i in 0..<row.scalarCount { c[s[r].scalar(i)] = c[s[r].scalar(i)] ?? c[row.scalar(i)] } }
            }
        }
        centers = c
        setNeedsDisplay()
        accessibilityElements = keys.map { k in
            let e = KeyElement(accessibilityContainer: self)
            e.accessibilityLabel = k.kind == .space ? "مسافة" : k.kind == .emoji ? "إيموجي" : k.kind == .lang ? "تغيير اللغة" : k.kind == .ret ? "إدخال" : k.kind == .globe ? "الكيبورد التالي" : k.label
            e.accessibilityIdentifier = "k_" + (k.value.isEmpty ? "\(k.kind)" : k.value)
            e.accessibilityTraits = .keyboardKey
            e.accessibilityFrameInContainerSpace = k.frame
            e.press = { [weak self] in self?.commit(k, at: CGPoint(x: k.frame.midX, y: k.frame.midY)) }
            return e
        }
    }

    private func digit(_ s: String) -> Key {
        let mine = cfg.symbol(lang.id, s)
        return Key(kind: .digit, label: s, value: s, hint: mine, alts: (mine.isEmpty ? [] : [mine]) + (Layouts.digitAlts[s] ?? []), base: s)
    }
    private func letter(_ r: Int, _ c: Int) -> Key {
        let b = lang.rows[r].scalar(c), up = shift != .off
        let v = up ? lang.shifted(r, c) : b
        let mine = cfg.symbol(lang.id, b)
        var alts = lang.alts[b] ?? []
        if up, lang.cased { alts = alts.map { $0.uppercased(with: lang.locale) } }
        if let s = lang.shift, !up { let x = s[r].scalar(c); if !alts.contains(x) { alts.append(x) } }
        return Key(kind: .char, label: v, value: v, hint: mine, alts: (mine.isEmpty ? [] : [mine]) + alts.filter { $0 != mine }, base: b)
    }

    private func place(_ row: [Key], y: CGFloat, h: CGFloat, cols: CGFloat) -> [Key] {
        let u = area.width / cols, total = row.reduce(0) { $0 + $1.width } * u
        var x = area.minX + (area.width - total) / 2
        return row.map { k in
            var k = k
            k.frame = CGRect(x: x, y: y, width: k.width * u, height: h)
            x += k.width * u
            return k
        }
    }
    private func placeSides(_ a: Key, _ row: [Key], _ b: Key, gap: CGFloat, y: CGFloat) -> [Key] {
        let u = unit
        var a = a, b = b
        a.frame = CGRect(x: area.minX, y: y, width: a.width * u, height: pitch)
        b.frame = CGRect(x: area.maxX - b.width * u, y: y, width: b.width * u, height: pitch)
        var x = a.frame.maxX + gap * u
        let mid = row.map { k -> Key in
            var k = k
            k.frame = CGRect(x: x, y: y, width: k.width * u, height: pitch)
            x += k.width * u
            return k
        }
        return [a] + mid + [b]
    }
    private func bottom(_ y: CGFloat) -> [Key] {
        var row = [Key(kind: .mode, label: page == .letters ? "123" : (lang.rtl ? "أ ب ج" : "ABC"), width: 1.25)]
        if showGlobe || cfg.globeKey { row.append(Key(kind: .globe, icon: "globe", width: 1.05)) }
        if cfg.langs.count > 1 { row.append(Key(kind: .lang, label: lang.short, width: 1.2)) }
        row.append(Key(kind: .space, label: lang.space, value: " ", width: 0))
        if cfg.atKey { row.append(Key(kind: .punct, label: "@", value: "@", width: 0.95)) }
        if cfg.punctKey { row.append(Key(kind: .punct, label: ".", value: ".", alts: Layouts.punct(rtl: lang.rtl), width: 0.95)) }
        if cfg.emojiKey { row.append(Key(kind: .emoji, icon: "face.smiling", width: 1.15)) }
        row.append(Key(kind: .ret, label: retTitle, icon: retTitle.isEmpty ? "return" : "", width: cfg.atKey ? 1.5 : 1.75))
        let u = area.width / 10
        let fixed = row.reduce(0) { $0 + $1.width }
        var x = area.minX
        return row.map { k in
            var k = k
            if k.width == 0 { k.width = 10 - fixed }
            k.frame = CGRect(x: x, y: y, width: k.width * u, height: pitch)
            x += k.width * u
            return k
        }
    }

    func unitPoint(_ p: CGPoint) -> (Float, Float) {
        (Float((p.x - area.minX) / unit), Float((p.y - row0) / pitch * 1.35 + 0.5))
    }

    // MARK: الرسم
    private func cap(_ k: Key) -> CGRect {
        let g = 2 + CGFloat(cfg.gap) * 2.4
        return k.frame.insetBy(dx: g, dy: g + 1.4)
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let held = Set(active.values.map { $0.index })
        let accent = theme.accent(cfg)
        for (i, k) in keys.enumerated() where k.frame.intersects(rect) {
            let r = cap(k), down = held.contains(i)
            let rad = min(r.height / 2, 3 + CGFloat(cfg.corner) * 13)
            let input = k.isInput || k.kind == .space
            var fill = input && k.kind != .digit ? theme.key : theme.special, ink = k.kind == .digit ? theme.text.withAlphaComponent(0.85) : theme.text
            if k.kind == .shift, shift != .off { fill = accent; ink = theme.onAccent(cfg) }
            if k.kind == .ret { fill = accent; ink = theme.onAccent(cfg) }
            if down { fill = theme.pressed; ink = theme.text }
            if !k.base.isEmpty, k.base == picked { fill = accent; ink = theme.onAccent(cfg) }
            if cfg.keyShapes || down || fill == accent {
                let path = UIBezierPath(roundedRect: r, cornerRadius: rad)
                if !theme.dark {
                    ctx.saveGState()
                    ctx.setShadow(offset: CGSize(width: 0, height: 1), blur: 0.5, color: UIColor(white: 0, alpha: 0.22).cgColor)
                    fill.setFill(); path.fill()
                    ctx.restoreGState()
                } else { fill.setFill(); path.fill() }
            }
            if !k.icon.isEmpty {
                let conf = UIImage.SymbolConfiguration(pointSize: 18, weight: cfg.bold ? .semibold : .regular)
                if let im = UIImage(systemName: k.icon, withConfiguration: conf)?.withTintColor(ink, renderingMode: .alwaysOriginal) {
                    im.draw(at: CGPoint(x: r.midX - im.size.width / 2, y: r.midY - im.size.height / 2))
                }
                continue
            }
            let showHint = cfg.hints && !k.hint.isEmpty && k.isInput
            var size: CGFloat, weight: UIFont.Weight = cfg.bold ? .medium : .regular
            switch k.kind {
            case .char: size = min(r.height * 0.56, lang.cols > 11 ? 21 : 23.5) * CGFloat(cfg.letterSize)
            case .digit: size = min(r.height * 0.58, 17) * CGFloat(cfg.letterSize)
            case .symbol, .punct: size = 20 * CGFloat(cfg.letterSize)
            case .space: size = 13
            case .lang: size = 14; weight = .semibold
            default: size = 15
            }
            if showHint, r.height < 40 { size *= 0.9 }
            var color = k.kind == .space ? theme.sub : ink
            if k.kind == .symbol, k.label.scalarCount > 1 { size = 15 }
            if down { color = ink }
            if k.kind == .lang {   // رمز تبديل اللغة: كرة صغيرة فوقها اسم اللغة الحالية
                let conf = UIImage.SymbolConfiguration(pointSize: 12, weight: .medium)
                if let im = UIImage(systemName: "globe", withConfiguration: conf)?.withTintColor(theme.sub, renderingMode: .alwaysOriginal) {
                    im.draw(at: CGPoint(x: r.midX - im.size.width / 2, y: r.minY + r.height * 0.27 - im.size.height / 2))
                }
                text(k.label, size, weight, ink, CGPoint(x: r.midX, y: r.minY + r.height * 0.68), r.width - 4)
                continue
            }
            text(k.label, size, weight, color, CGPoint(x: r.midX, y: r.midY - (showHint ? r.height * 0.13 : 0)), k.kind == .char ? r.width * 0.84 : r.width - 4)
            if showHint {
                let h = k.hint.count > 3 ? String(k.hint.prefix(2)) + "…" : k.hint
                text(h, min(11, r.height * 0.26), .medium, fill == accent ? ink : theme.dark ? accent : theme.sub, CGPoint(x: r.midX, y: r.maxY - r.height * 0.17), r.width - 2)
            }
        }
    }

    private func text(_ s: String, _ size: CGFloat, _ w: UIFont.Weight, _ c: UIColor, _ p: CGPoint, _ maxW: CGFloat) {
        var f = UIFont.systemFont(ofSize: size, weight: w)
        var sz = (s as NSString).size(withAttributes: [.font: f])
        if sz.width > maxW, maxW > 6 {
            f = UIFont.systemFont(ofSize: max(7, size * maxW / sz.width), weight: w)
            sz = (s as NSString).size(withAttributes: [.font: f])
        }
        (s as NSString).draw(at: CGPoint(x: p.x - sz.width / 2, y: p.y - sz.height / 2), withAttributes: [.font: f, .foregroundColor: c])
    }

    // MARK: اللمس
    private struct Hold {
        var index: Int
        var start: CGPoint
        var last: CGPoint
        var path: [CGPoint]
        var gliding = false
        var cursor = false
        var options: Bubble?
        var deleting = false
        var steps = 0
        var swiped = 0
        var timer: Timer?
    }
    private var active: [ObjectIdentifier: Hold] = [:]
    private var order: [ObjectIdentifier] = []
    private var preview: Bubble?
    private let trail = CAShapeLayer()

    private func nearest(_ p: CGPoint) -> Int? {
        var best = CGFloat.infinity, at: Int?
        for (i, k) in keys.enumerated() {
            let dx = max(k.frame.minX - p.x, 0, p.x - k.frame.maxX), dy = max(k.frame.minY - p.y, 0, p.y - k.frame.maxY)
            let d = dx * dx + dy * dy
            if d < best { best = d; at = i; if d == 0 { break } }
        }
        return at
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            let p = t.location(in: self), id = ObjectIdentifier(t)
            guard let i = nearest(p) else { continue }
            let k = keys[i]
            if let pick = onPick {
                if k.kind == .char || k.kind == .digit { pick(k) } else if k.kind == .lang { delegate?.keysTap(k, at: p) }
                continue
            }
            // الإصبع الثاني يثبّت حرف الأول فوراً (كتابة سريعة بإصبعين)
            for o in order where active[o] != nil && active[o]!.options == nil && !active[o]!.gliding {
                let h = active[o]!
                if keys.indices.contains(h.index), keys[h.index].isInput { finish(o); commit(keys[h.index], at: h.start) }
            }
            var h = Hold(index: i, start: p, last: p, path: [p])
            delegate?.keysFeedback()
            switch k.kind {
            case .delete:
                h.deleting = true
                delegate?.keysDelete(word: false)
                h.timer = Timer.scheduledTimer(withTimeInterval: 0.42, repeats: false) { [weak self] _ in self?.repeatDelete(id) }
            case .space where cfg.spaceCursor, .mode, .emoji:
                h.timer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: false) { [weak self] _ in self?.held(id) }
            case .lang, .char, .digit, .symbol, .punct:
                h.timer = Timer.scheduledTimer(withTimeInterval: k.kind == .lang ? 0.4 : cfg.holdDelay, repeats: false) { [weak self] _ in self?.held(id) }
            default: break
            }
            active[id] = h
            order.append(id)
            if cfg.popups, k.isInput, k.kind != .punct { showPreview(k) }
            setNeedsDisplay(k.frame)
        }
    }

    private func repeatDelete(_ id: ObjectIdentifier) {
        guard var h = active[id], h.deleting, h.swiped == 0 else { return }
        h.steps += 1
        delegate?.keysFeedback()
        delegate?.keysDelete(word: h.steps > 22)
        let next = h.steps > 22 ? 0.18 : 0.085
        h.timer = Timer.scheduledTimer(withTimeInterval: next, repeats: false) { [weak self] _ in self?.repeatDelete(id) }
        active[id] = h
    }

    private func held(_ id: ObjectIdentifier) {
        guard var h = active[id], !h.gliding, keys.indices.contains(h.index) else { return }
        let k = keys[h.index]
        h.timer = nil
        hidePreview()
        switch k.kind {
        case .space:
            h.cursor = true
            h.start = h.last
            delegate?.keysFeedback()
        case .mode, .emoji:
            finish(id)
            delegate?.keysTools()
            return
        case .lang:
            let menu = delegate?.keysLangMenu ?? []
            h.options = bubble(menu.map(\.title), over: k, wide: true)
        default:
            guard !k.alts.isEmpty else { active[id] = h; if cfg.popups { showPreview(k) }; return }
            h.options = bubble(k.alts, over: k, wide: false)
            delegate?.keysFeedback()
        }
        active[id] = h
        setNeedsDisplay(k.frame)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            let id = ObjectIdentifier(t)
            guard var h = active[id], keys.indices.contains(h.index) else { continue }
            let p = t.location(in: self), k = keys[h.index]
            defer { h.last = p; if active[id] != nil { active[id] = h } }
            if let b = h.options { b.select(at: convert(p, to: b), moved: hypot(p.x - h.start.x, p.y - h.start.y) > 8); continue }
            if h.cursor {
                let s = Int((p.x - h.start.x) / 9)
                if s != h.steps { delegate?.keysCursor(s - h.steps); h.steps = s }
                continue
            }
            if h.deleting {
                guard cfg.deleteSwipe else { continue }
                let s = Int((h.start.x - p.x) / 26)
                if s > h.swiped {
                    h.timer?.invalidate(); h.timer = nil
                    for _ in h.swiped..<s { delegate?.keysFeedback(); delegate?.keysDelete(word: true) }
                    h.swiped = s
                }
                continue
            }
            if k.kind == .char, page == .letters {
                for c in event?.coalescedTouches(for: t) ?? [t] { h.path.append(c.location(in: self)) }
                if !h.gliding, cfg.glide, glideAllowed, active.count == 1, !k.frame.insetBy(dx: -6, dy: -8).contains(p), hypot(p.x - h.start.x, p.y - h.start.y) > unit * 0.95 {
                    h.gliding = true
                    h.timer?.invalidate(); h.timer = nil
                    hidePreview()
                    setNeedsDisplay(k.frame)
                }
                if h.gliding {
                    let path = UIBezierPath()
                    let tail = h.path.suffix(48)
                    path.move(to: tail.first!)
                    tail.dropFirst().forEach { path.addLine(to: $0) }
                    trail.strokeColor = theme.accent(cfg).withAlphaComponent(0.55).cgColor
                    trail.path = path.cgPath
                }
                continue
            }
            // انزلاق بسيط إلى مفتاح مجاور في صفحات الرموز
            if k.isInput, let n = nearest(p), n != h.index, keys[n].isInput {
                setNeedsDisplay(k.frame); h.index = n; setNeedsDisplay(keys[n].frame)
                if cfg.popups { showPreview(keys[n]) }
            }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            let id = ObjectIdentifier(t)
            guard let h = active[id] else { continue }
            finish(id)
            guard keys.indices.contains(h.index) else { continue }
            let k = keys[h.index]
            if h.deleting { delegate?.keysDeleteEnded(); continue }
            if h.cursor { continue }
            if let b = h.options {
                guard let s = b.selected else { continue }
                if k.kind == .lang { if let m = delegate?.keysLangMenu, m.indices.contains(s) { delegate?.keysLang(m[s].id) } }
                else { delegate?.keysAlt(b.items[s], of: k) }
                continue
            }
            if h.gliding {
                delegate?.keysGlide(h.path.map(unitPoint))
                continue
            }
            commit(k, at: h.start)
        }
    }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { touches.forEach { finish(ObjectIdentifier($0)) } }

    func cancelAll() { order.forEach { finish($0) } }

    private func finish(_ id: ObjectIdentifier) {
        guard let h = active.removeValue(forKey: id) else { return }
        order.removeAll { $0 == id }
        h.timer?.invalidate()
        h.options?.removeFromSuperview()
        trail.path = nil
        hidePreview()
        if keys.indices.contains(h.index) { setNeedsDisplay(keys[h.index].frame) }
    }
    private func commit(_ k: Key, at p: CGPoint) {
        if let pick = onPick, k.kind == .char || k.kind == .digit { pick(k); return }
        if k.kind == .delete { delegate?.keysDelete(word: false); delegate?.keysDeleteEnded(); return }
        delegate?.keysTap(k, at: p)
    }

    // MARK: الفقاعات
    /// للمعاينة والاختبار: يعرض خيارات الضغطة الطويلة لحرف
    func demoHold(_ base: String) {
        guard let k = keys.first(where: { $0.base == base }) else { return }
        _ = bubble(k.alts, over: k, wide: false)
    }
    private func showPreview(_ k: Key) {
        guard let o = overlay else { return }
        hidePreview()
        let b = Bubble(items: [k.label], theme: theme, cfg: cfg, cell: CGSize(width: max(46, k.frame.width * 1.25), height: 50), cols: 1, font: 30)
        b.selected = nil
        put(b, over: k, in: o)
        preview = b
    }
    private func hidePreview() { preview?.removeFromSuperview(); preview = nil }

    private func bubble(_ items: [String], over k: Key, wide: Bool) -> Bubble? {
        guard let o = overlay, !items.isEmpty else { return nil }
        let longest = items.map { ($0 as NSString).size(withAttributes: [.font: UIFont.systemFont(ofSize: wide ? 15 : 22)]).width }.max() ?? 20
        let w = min(max(wide ? 84 : 40, longest + 18), o.bounds.width / 3)
        let cols = max(1, min(items.count, wide ? 3 : 8, Int((o.bounds.width - 12) / w)))
        let b = Bubble(items: items, theme: theme, cfg: cfg, cell: CGSize(width: w, height: wide ? 38 : 46), cols: cols, font: wide ? 15 : 22)
        put(b, over: k, in: o)
        return b
    }
    private func put(_ b: Bubble, over k: Key, in o: UIView) {
        let f = convert(cap(k), to: o)
        var x = f.midX - b.bounds.width / 2
        if b.items.count > 1 {   // الخيار الأول فوق الإصبع
            x = f.midX - b.cell.width / 2 - 6
            if x + b.bounds.width > o.bounds.width - 3 { x = o.bounds.width - 3 - b.bounds.width }
        }
        x = max(3, min(x, o.bounds.width - 3 - b.bounds.width))
        let y = max(1, f.minY - b.bounds.height - 4)
        b.frame.origin = CGPoint(x: x, y: y)
        o.addSubview(b)
        if b.items.count > 1 { b.anchor = min(b.cols - 1, max(0, Int((f.midX - x - 6) / b.cell.width))) }
    }
}

final class KeyElement: UIAccessibilityElement {
    var press: (() -> Void)?
    override func accessibilityActivate() -> Bool { press?(); return press != nil }
}

/// فقاعة الحرف المكبّر أو خيارات الضغطة الطويلة
final class Bubble: UIView {
    let items: [String], theme: Theme, cfg: Config, cell: CGSize, cols: Int, font: CGFloat
    var selected: Int? = 0 { didSet { if oldValue != selected { setNeedsDisplay() } } }
    /// العمود الواقع فوق الإصبع يعرض الخيار الأول
    var anchor = 0 { didSet { setNeedsDisplay() } }

    init(items: [String], theme: Theme, cfg: Config, cell: CGSize, cols: Int, font: CGFloat) {
        self.items = items; self.theme = theme; self.cfg = cfg; self.cell = cell; self.cols = cols; self.font = font
        let rows = (items.count + cols - 1) / cols
        super.init(frame: CGRect(x: 0, y: 0, width: CGFloat(cols) * cell.width + 12, height: CGFloat(rows) * cell.height + 8))
        backgroundColor = .clear
        isUserInteractionEnabled = false
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.3
        layer.shadowRadius = 8
        layer.shadowOffset = CGSize(width: 0, height: 3)
    }
    required init?(coder: NSCoder) { fatalError() }

    /// ترتيب الخانات: الخيار الأول في خانة الإصبع ثم الأقرب فالأقرب
    private var slots: [Int] {
        let rows = (items.count + cols - 1) / cols
        var out: [Int] = []
        for r in 0..<rows {
            let line: [Int] = Array(0..<cols).sorted { (a: Int, b: Int) -> Bool in
                let x = abs(a - anchor), y = abs(b - anchor)
                return x == y ? a > b : x < y
            }
            let base: Int = (rows - 1 - r) * cols
            for c in line { out.append(base + c) }   // الصف الأقرب للإصبع أولاً
        }
        return Array(out.prefix(items.count))
    }
    private func rect(_ slot: Int) -> CGRect {
        CGRect(x: 6 + CGFloat(slot % cols) * cell.width, y: 4 + CGFloat(slot / cols) * cell.height, width: cell.width, height: cell.height)
    }
    func select(at p: CGPoint, moved: Bool) {
        guard moved else { return }
        if p.y > bounds.maxY + 130 { selected = nil; return }   // سحب للأسفل = إلغاء
        let c = CGPoint(x: min(max(p.x, 7), bounds.width - 7), y: min(max(p.y, 5), bounds.height - 5))
        for (i, s) in slots.enumerated() where rect(s).contains(c) { selected = i; return }
    }
    override func draw(_ rect0: CGRect) {
        (theme.dark ? theme.pressed : UIColor.white).setFill()
        UIBezierPath(roundedRect: bounds, cornerRadius: 12).fill()
        for (i, s) in slots.enumerated() {
            let r = rect(s), on = selected == i && items.count > 0 && anchorVisible
            if on { theme.accent(cfg).setFill(); UIBezierPath(roundedRect: r.insetBy(dx: 1, dy: 1), cornerRadius: 9).fill() }
            let para = NSMutableParagraphStyle(); para.alignment = .center; para.lineBreakMode = .byTruncatingTail
            let a: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: font), .foregroundColor: on ? theme.onAccent(cfg) : theme.text, .paragraphStyle: para]
            let h = (items[i] as NSString).size(withAttributes: a).height
            (items[i] as NSString).draw(in: CGRect(x: r.minX + 2, y: r.midY - h / 2, width: r.width - 4, height: h), withAttributes: a)
        }
    }
    private var anchorVisible: Bool { selected != nil }
}
