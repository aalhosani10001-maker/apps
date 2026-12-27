import ImageIO
import UIKit

struct GifItem: Codable, Equatable {
    var f: String        // اسم الملف
    var t = ""           // النص
    var k = ""           // كلمات
    var c = 0            // القسم
    var url: URL?
    var data: Data? { (url ?? Res.bundle.url(forResource: f, withExtension: "gif")).flatMap { try? Data(contentsOf: $0) } }
    enum CodingKeys: String, CodingKey { case f, t, k, c }
}

/// المجموعة العربية المرفقة + ما يضيفه المستخدم بنفسه (يبقى داخل الكيبورد)
final class Gifs {
    static let shared = Gifs()
    static let groups = ["الكل", "تحية", "شكر", "دعاء", "تهنئة", "ردود", "صوري"]
    let items: [GifItem] = (try? JSONDecoder().decode([GifItem].self, from: Res.data("gifs", "json"))) ?? []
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
    func list(_ g: Int) -> [GifItem] { g == 0 ? items + mine : g == Gifs.groups.count - 1 ? mine : items.filter { $0.c == g - 1 } }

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
    static func copy(_ g: GifItem) -> Bool {
        guard let d = g.data else { return false }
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

    init(core: KeyboardCore) {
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
        for (i, n) in Gifs.groups.enumerated() {
            let b = UIButton(type: .custom)
            b.setTitle(n, for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: 13.5, weight: .medium)
            b.addAction(UIAction { [weak self] _ in self?.go(i) }, for: .touchUpInside)
            chips.append(b)
            strip.addSubview(b)
        }
        for l in [empty, toast] { l.textAlignment = .center; l.numberOfLines = 0; l.font = .systemFont(ofSize: 14, weight: .medium) }
        toast.alpha = 0
        toast.layer.cornerRadius = 14
        toast.clipsToBounds = true
        empty.text = "انسخ أي صورة أو صورة متحركة، ثم اضغط علامة الزائد لتبقى هنا. الضغطة الطويلة تحذفها."
        [grid, empty, strip, toast].forEach(body.addSubview)
        addHeaderButton("plus", "إضافة الصورة المنسوخة") { [weak self] in self?.add() }
        items = Gifs.shared.list(0)
    }
    required init?(coder: NSCoder) { fatalError() }

    private func go(_ i: Int) {
        group = i
        items = Gifs.shared.list(i)
        grid.reloadData()
        grid.setContentOffset(.zero, animated: false)
        paint()
    }
    private func paint() {
        guard let core else { return }
        empty.isHidden = !(group == Gifs.groups.count - 1 && items.isEmpty)
        empty.textColor = core.theme.sub
        toast.backgroundColor = core.theme.accent(core.cfg)
        toast.textColor = core.theme.onAccent(core.cfg)
        for (i, b) in chips.enumerated() {
            b.backgroundColor = i == group ? core.theme.text : core.theme.special
            b.setTitleColor(i == group ? core.theme.bg : core.theme.text, for: .normal)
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
    private func add() {
        guard access else { return }
        core?.keysFeedback()
        if Gifs.shared.addFromClipboard() { go(Gifs.groups.count - 1); say("أُضيفت إلى صوري") } else { say("انسخ صورة أولاً ثم اضغط الزائد") }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = body.bounds.width, h = body.bounds.height, sh: CGFloat = 40
        strip.frame = CGRect(x: 0, y: 0, width: w, height: sh)
        let widths = chips.map { max(52, $0.intrinsicContentSize.width + 24) }, total = widths.reduce(8) { $0 + $1 + 6 }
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
        empty.frame = grid.frame.insetBy(dx: 36, dy: 8)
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
        if Gifs.copy(items[p.item]) { say("نُسخت. اضغط مطولاً في خانة الكتابة ثم اختر اللصق") }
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
        GifCell.queue.async { [weak self] in
            guard let d = g.data else { return }
            let f = Gifs.frames(d, size: 168), t = Gifs.duration(d)
            DispatchQueue.main.async {
                guard let self, self.name == want else { return }
                // حركة أقل لمن اختارها في إعدادات الجهاز
                self.v.image = f.count > 1 && !UIAccessibility.isReduceMotionEnabled ? UIImage.animatedImage(with: f, duration: t) : f.first
            }
        }
    }
    func clear() { name = ""; v.image = nil }
    override func prepareForReuse() { super.prepareForReuse(); clear() }
}
