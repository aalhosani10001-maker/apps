import ImageIO
import UIKit

struct GifItem: Codable, Equatable {
    var f: String        // اسم الملف
    var t = ""           // النص
    var k = ""           // كلمات
    var c = 0            // القسم
    var url: URL?
    var thumb: URL?      // صورة مصغرة من الإنترنت
    var remote: URL?     // الملف الذي يُنسخ
    var data: Data? { (url ?? Res.bundle.url(forResource: f, withExtension: "gif")).flatMap { try? Data(contentsOf: $0) } }
    enum CodingKeys: String, CodingKey { case f, t, k, c }
}

/// المجموعة العربية المرفقة + ما يضيفه المستخدم بنفسه (يبقى داخل الكيبورد)
final class Gifs {
    static let shared = Gifs()
    static let groups = ["الكل", "إنترنت", "عربي", "ضحك", "حب", "زعل", "ردود", "احتفال", "حيوانات", "صوري"]
    static let online = 1
    /// الأقسام في الملف: 0-4 مجموعته العربية، 10-15 الوجوه
    let items: [GifItem] = ["gifs", "faces"].flatMap { (try? JSONDecoder().decode([GifItem].self, from: Res.data($0, "json"))) ?? [] }
    private(set) var mine: [GifItem] = []
    private let folder: URL = {
        let u = URL.documentsDirectory.appending(path: "gifs")
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }()
    init() { load() }

    private func load() {
        let all = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        mine = all.sorted { $0.lastPathComponent > $1.lastPathComponent }.map { GifItem(f: $0.lastPathComponent, t: "صورتي", url: $0) }
    }
    func list(_ g: Int) -> [GifItem] { g == 0 ? items + mine : g == Gifs.groups.count - 1 ? mine : g == Gifs.online ? [] : items.filter { g == 2 ? $0.c < 10 : $0.c == g + 7 } }
    func search(_ q: String) -> [GifItem] {
        let t = Emoji.norm(q).split(separator: " ").map { $0.hasPrefix("ال") && $0.count > 4 ? String($0.dropFirst(2)) : String($0) }
        guard !t.isEmpty else { return [] }
        var a: [GifItem] = [], b: [GifItem] = []
        for i in items {
            let k = " " + Emoji.norm(i.t + " " + i.k) + " "
            if t.allSatisfy({ k.contains(" \($0) ") }) { a.append(i) } else if t.allSatisfy({ k.contains($0) }) { b.append(i) }
        }
        return a + b
    }

    /// يضيف الصورة المنسوخة: متحركة كما هي، والثابتة تُصغّر
    func addFromClipboard() -> Bool {
        let pb = UIPasteboard.general
        var d = pb.data(forPasteboardType: "com.compuserve.gif"), ext = "gif"
        if d == nil, let im = pb.image {
            let k = min(1, 512 / max(im.size.width, im.size.height, 1)), s = CGSize(width: im.size.width * k, height: im.size.height * k)
            let f = UIGraphicsImageRendererFormat(); f.scale = 1
            d = UIGraphicsImageRenderer(size: s, format: f).pngData { _ in im.draw(in: CGRect(origin: .zero, size: s)) }
            ext = "png"
        }
        guard let d, d.count < 8_000_000, mine.count < 60 else { return false }
        let n = "\(Int(Date().timeIntervalSince1970 * 1000)).\(ext)"
        guard (try? d.write(to: folder.appending(path: n))) != nil else { return false }
        load()
        return true
    }
    func remove(_ g: GifItem) {
        if let u = g.url { try? FileManager.default.removeItem(at: u) }
        load()
    }

    @discardableResult
    static func copy(_ g: GifItem, data: Data? = nil) -> Bool {
        guard let d = data ?? g.data else { return false }
        UIPasteboard.general.setData(d, forPasteboardType: g.f.hasSuffix(".png") ? "public.png" : "com.compuserve.gif")
        UserDefaults.standard.set(UIPasteboard.general.changeCount, forKey: "pbCount")
        return true
    }

    /// إطارات مصغّرة ونصف العدد: ذاكرة الكيبورد محدودة
    static func frames(_ d: Data, size: Int) -> [UIImage] {
        guard let s = CGImageSourceCreateWithData(d as CFData, nil) else { return [] }
        let n = CGImageSourceGetCount(s), step = max(1, n > 12 ? (n + 23) / 24 : 1)
        let o = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: size, kCGImageSourceShouldCacheImmediately: true] as CFDictionary
        return stride(from: 0, to: n, by: step).compactMap { CGImageSourceCreateThumbnailAtIndex(s, $0, o).map { UIImage(cgImage: $0) } }
    }
    static func duration(_ d: Data) -> Double {
        guard let s = CGImageSourceCreateWithData(d as CFData, nil) else { return 2 }
        let t = (0..<CGImageSourceGetCount(s)).reduce(0.0) { sum, i in
            let p = (CGImageSourceCopyPropertiesAtIndex(s, i, nil) as? [CFString: Any])?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            return sum + max(0.02, p?[kCGImagePropertyGIFDelayTime] as? Double ?? 0.1)
        }
        return max(0.3, t)
    }
}

final class GifPanel: Panel, UICollectionViewDataSource, UICollectionViewDelegate {
    private let layout = UICollectionViewFlowLayout()
    private lazy var grid = UICollectionView(frame: .zero, collectionViewLayout: layout)
    private let strip = UIScrollView()
    private var chips: [UIButton] = []
    private let empty = UILabel(), toast = UILabel()
    private var group = 0
    private var items: [GifItem] = []
    private let query: String
    private var page = 0, more = false, loading = false, ticket = 0
    private let setup = UIButton(type: .custom)

    init(core: KeyboardCore, query: String = "") {
        self.query = query
        super.init(core: core, title: "")
        addPages(selected: 1)
        layout.minimumLineSpacing = 6
        layout.minimumInteritemSpacing = 6
        layout.sectionInset = UIEdgeInsets(top: 2, left: 7, bottom: 8, right: 7)
        grid.dataSource = self
        grid.delegate = self
        grid.backgroundColor = .clear
        grid.semanticContentAttribute = .forceRightToLeft
        grid.register(GifCell.self, forCellWithReuseIdentifier: "g")
        grid.accessibilityIdentifier = "gifGrid"
        grid.addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(hold(_:))))
        strip.showsHorizontalScrollIndicator = false
        for (i, n) in ([query.isEmpty ? "بحث" : query] + Gifs.groups).enumerated() {   // الخانة الأولى للبحث
            let i = i - 1
            let b = UIButton(type: .custom)
            b.setTitle(n, for: .normal)
            if i < 0 {
                b.setImage(UIImage(systemName: "magnifyingglass", withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .semibold)), for: .normal)
                b.semanticContentAttribute = .forceRightToLeft
                b.accessibilityIdentifier = "gifSearch"
            }
            b.titleLabel?.font = .systemFont(ofSize: 13.5, weight: .medium)
            b.addAction(UIAction { [weak self] _ in
                guard let self else { return }
                self.core?.keysFeedback()
                if i < 0 { self.core?.beginSearch(gifs: true) } else { self.go(i) }
            }, for: .touchUpInside)
            if i == Gifs.online { b.addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(forget(_:)))) }
            chips.append(b)
            strip.addSubview(b)
        }
        for l in [empty, toast] { l.textAlignment = .center; l.numberOfLines = 0; l.font = .systemFont(ofSize: 14, weight: .medium) }
        toast.alpha = 0
        toast.layer.cornerRadius = 14
        toast.clipsToBounds = true
        setup.setTitle("لصق الرمز", for: .normal)
        setup.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        setup.layer.cornerRadius = 18
        setup.addAction(UIAction { [weak self] _ in self?.pasteKey() }, for: .touchUpInside)
        [grid, empty, setup, strip, toast].forEach(body.addSubview)
        addHeaderButton("plus", "إضافة الصورة المنسوخة") { [weak self] in self?.add() }
        if query.isEmpty { items = Gifs.shared.list(0) } else {
            group = -1
            items = Gifs.shared.search(query)
            if Klipy.key != nil { fetch() }
        }
    }
    required init?(coder: NSCoder) { fatalError() }

    func go(_ i: Int) {
        group = i
        items = Gifs.shared.list(i)
        ticket += 1; page = 0; more = false; loading = false
        grid.reloadData()
        grid.setContentOffset(.zero, animated: false)
        if i == Gifs.online, Klipy.key != nil { fetch() }
        paint()
    }
    private func paint() {
        guard let core else { return }
        let ask = group == Gifs.online && Klipy.key == nil
        empty.isHidden = !items.isEmpty
        empty.text = ask ? "مقاطع مضحكة من الإنترنت. أنشئ حساباً مجانياً في موقع كليبي، انسخ الرمز، ثم اضغط الزر."
            : loading ? "جارٍ التحميل…"
            : group == Gifs.groups.count - 1 ? "انسخ أي صورة أو صورة متحركة، ثم اضغط علامة الزائد لتبقى هنا. الضغطة الطويلة تحذفها."
            : group < 0 && Klipy.key == nil ? "لا نتائج لكلمة «\(query)». فعّل قسم «إنترنت» لنتائج أكثر."
            : "لا توجد نتائج"
        setup.isHidden = !ask
        setup.backgroundColor = core.theme.accent(core.cfg)
        setup.setTitleColor(core.theme.onAccent(core.cfg), for: .normal)
        empty.textColor = core.theme.sub
        toast.backgroundColor = core.theme.accent(core.cfg)
        toast.textColor = core.theme.onAccent(core.cfg)
        for (i, b) in chips.enumerated() {
            let on = i - 1 == group
            b.backgroundColor = on ? core.theme.text : core.theme.special
            b.setTitleColor(on ? core.theme.bg : core.theme.text, for: .normal)
            b.tintColor = on ? core.theme.bg : core.theme.text
        }
    }
    override func restyle() { super.restyle(); paint() }

    private func say(_ s: String) {
        toast.text = s
        setNeedsLayout(); layoutIfNeeded()
        UIView.animate(withDuration: 0.15) { self.toast.alpha = 1 }
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(hush), object: nil)
        perform(#selector(hush), with: nil, afterDelay: 3)
    }
    @objc private func hush() { UIView.animate(withDuration: 0.25) { self.toast.alpha = 0 } }
    private var access: Bool {
        if core?.target?.fullAccess ?? false { return true }
        say("فعّل «السماح بالوصول الكامل» من إعدادات الآيفون أولاً")
        return false
    }
    // MARK: الإنترنت
    private func fetch() {
        guard !loading, access else { return }
        loading = true
        let mine = ticket, next = page + 1, q = group < 0 ? query : ""
        paint()
        Task { @MainActor [weak self] in
            do {
                let r = try await Klipy.load(q, page: next)
                guard let self, self.ticket == mine else { return }
                self.loading = false; self.page = next; self.more = r.more && !r.items.isEmpty
                let known = Set(self.items.map(\.f))
                self.items += r.items.filter { !known.contains($0.f) }
                self.grid.reloadData()
                self.paint()
            } catch {
                guard let self, self.ticket == mine else { return }
                self.loading = false; self.more = false
                self.paint()
                switch error as? Klipy.Failure {
                case .badKey: self.say("الرمز غير صحيح. اضغط مطولاً على «إنترنت» لحذفه ولصق غيره")
                case .busy: self.say("وصلت لحد البحث المجاني، جرّب بعد قليل")
                default: self.say("تعذر الاتصال بالإنترنت")
                }
            }
        }
    }
    private func pasteKey() {
        guard access else { return }
        core?.keysFeedback()
        let s = (UIPasteboard.general.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard Klipy.looksLikeKey(s) else { say("انسخ الرمز من موقع كليبي أولاً"); return }
        Klipy.key = s
        core?.saveClips { $0.removeAll { $0.text == s } }   // لا يبقى الرمز في الحافظة
        go(Gifs.online)
    }
    @objc private func forget(_ g: UILongPressGestureRecognizer) {
        guard g.state == .began, Klipy.key != nil else { return }
        core?.keysFeedback()
        Klipy.key = nil
        go(Gifs.online)
        say("حُذف الرمز")
    }
    func collectionView(_ c: UICollectionView, willDisplay cell: UICollectionViewCell, forItemAt p: IndexPath) {
        if more, p.item >= items.count - 4 { fetch() }
    }

    private func add() {
        guard access else { return }
        core?.keysFeedback()
        if Gifs.shared.addFromClipboard() { go(Gifs.groups.count - 1); say("أُضيفت إلى صوري") } else { say("انسخ صورة أولاً ثم اضغط الزائد") }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = body.bounds.width, h = body.bounds.height, sh: CGFloat = 40
        strip.frame = CGRect(x: 0, y: 0, width: w, height: sh)
        let widths = chips.map { min(170, max(52, $0.intrinsicContentSize.width + 26)) }, total = widths.reduce(8) { $0 + $1 + 6 }
        let first = strip.contentSize.width != max(w, total)
        strip.contentSize = CGSize(width: max(w, total), height: sh)
        var x = strip.contentSize.width - 7
        for (b, cw) in zip(chips, widths) {   // من اليمين
            b.frame = CGRect(x: x - cw, y: 3, width: cw, height: 32)
            b.layer.cornerRadius = 16
            x -= cw + 6
        }
        if first { strip.contentOffset.x = strip.contentSize.width - w }
        grid.frame = CGRect(x: 0, y: sh, width: w, height: h - sh)
        let cols = max(3, floor(w / 128)), s = floor((w - 14 - 6 * (cols - 1)) / cols)
        if layout.itemSize.width != s { layout.itemSize = CGSize(width: s, height: s); layout.invalidateLayout() }
        empty.frame = grid.frame.insetBy(dx: 30, dy: 8)
        if !setup.isHidden { empty.frame.size.height -= 52 }
        setup.frame = CGRect(x: (w - 150) / 2, y: h - 54, width: 150, height: 38)
        let ts = toast.sizeThatFits(CGSize(width: w - 60, height: 80))
        toast.frame = CGRect(x: (w - ts.width - 28) / 2, y: h - ts.height - 26, width: ts.width + 28, height: ts.height + 16)
    }

    func collectionView(_ c: UICollectionView, numberOfItemsInSection s: Int) -> Int { items.count }
    func collectionView(_ c: UICollectionView, cellForItemAt p: IndexPath) -> UICollectionViewCell {
        let cell = c.dequeueReusableCell(withReuseIdentifier: "g", for: p) as! GifCell
        cell.show(items[p.item])
        return cell
    }
    func collectionView(_ c: UICollectionView, didEndDisplaying cell: UICollectionViewCell, forItemAt p: IndexPath) { (cell as? GifCell)?.clear() }
    func collectionView(_ c: UICollectionView, didSelectItemAt p: IndexPath) {
        guard access, items.indices.contains(p.item) else { return }
        core?.keysFeedback()
        let g = items[p.item]
        if let u = g.remote {
            say("جارٍ التحميل…")
            Task { @MainActor [weak self] in
                guard let r = try? await URLSession.shared.data(from: u), (r.1 as? HTTPURLResponse)?.statusCode == 200, r.0.count < 12_000_000, Gifs.copy(g, data: r.0) else { self?.say("تعذر تحميل الصورة"); return }
                self?.say("نُسخت. اضغط مطولاً في خانة الكتابة ثم اختر اللصق")
            }
            return
        }
        if Gifs.copy(g) { say("نُسخت. اضغط مطولاً في خانة الكتابة ثم اختر اللصق") }
    }
    @objc private func hold(_ g: UILongPressGestureRecognizer) {
        guard g.state == .began, let p = grid.indexPathForItem(at: g.location(in: grid)), items[p.item].url != nil else { return }
        core?.keysFeedback()
        Gifs.shared.remove(items[p.item])
        go(group)
        say("حُذفت")
    }
}

private final class GifCell: UICollectionViewCell {
    private let v = UIImageView()
    private var name = ""
    private var task: URLSessionDataTask?
    private static let queue = DispatchQueue(label: "gifs", qos: .userInitiated)
    override init(frame: CGRect) {
        super.init(frame: frame)
        v.contentMode = .scaleAspectFill
        v.clipsToBounds = true
        v.layer.cornerRadius = 14
        v.backgroundColor = UIColor(white: 0.5, alpha: 0.18)
        contentView.addSubview(v)
        isAccessibilityElement = true
        accessibilityTraits = .button
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() { super.layoutSubviews(); v.frame = contentView.bounds }
    override var isHighlighted: Bool { didSet { UIView.animate(withDuration: 0.12) { self.v.transform = self.isHighlighted ? CGAffineTransform(scaleX: 0.93, y: 0.93) : .identity } } }

    func show(_ g: GifItem) {
        clear()
        name = g.f
        accessibilityLabel = g.t
        let want = g.f
        if let u = g.thumb {
            task = URLSession.shared.dataTask(with: u) { [weak self] d, _, _ in
                guard let d, d.count < 4_000_000 else { return }
                self?.decode(d, want)
            }
            task?.resume()
            return
        }
        GifCell.queue.async { [weak self] in if let d = g.data { self?.decode(d, want) } }
    }
    private func decode(_ d: Data, _ want: String) {
        GifCell.queue.async { [weak self] in
            let f = Gifs.frames(d, size: 168), t = Gifs.duration(d)
            DispatchQueue.main.async {
                guard let self, self.name == want else { return }
                // حركة أقل لمن اختارها في إعدادات الجهاز
                self.v.image = f.count > 1 && !UIAccessibility.isReduceMotionEnabled ? UIImage.animatedImage(with: f, duration: t) : f.first
            }
        }
    }
    func clear() { name = ""; v.image = nil; task?.cancel(); task = nil }
    override func prepareForReuse() { super.prepareForReuse(); clear() }
}
