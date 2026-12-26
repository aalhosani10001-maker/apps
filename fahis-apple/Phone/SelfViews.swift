import AVFoundation
import UIKit

/// أساس الشاشات الكاملة للاختبار
class FullVC: UIViewController {
    var done: (([String: Any]) -> Void)?
    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { .all }
    init() { super.init(nibName: nil, bundle: nil); modalPresentationStyle = .fullScreen }
    required init?(coder: NSCoder) { fatalError() }
    func finish(_ d: [String: Any]) { let f = done; done = nil; dismiss(animated: false) { f?(d.merging(["done": true]) { $1 }) } }
    func button(_ t: String, _ a: Selector) -> UIButton {
        let b = UIButton(type: .system); b.setTitle(t, for: .normal); b.titleLabel?.font = .systemFont(ofSize: 18, weight: .semibold); b.setTitleColor(.white, for: .normal)
        b.backgroundColor = UIColor(red: 0.09, green: 0.2, blue: 0.31, alpha: 0.92); b.layer.cornerRadius = 14; b.contentEdgeInsets = UIEdgeInsets(top: 13, left: 22, bottom: 13, right: 22); b.addTarget(self, action: a, for: .touchUpInside); b.translatesAutoresizingMaskIntoConstraints = false; return b }
}

final class ColorsVC: FullVC {
    static let count = 9; private var i = 0; private let hint = UILabel(), pic = PatternView(); private var old: CGFloat = 0.5
    override func viewDidLoad() {
        pic.frame = view.bounds; pic.autoresizingMask = [.flexibleWidth, .flexibleHeight]; view.addSubview(pic)
        hint.text = "دوّر على نقطة أو خط أو بقعة\nالمس الشاشة للون التالي"; hint.numberOfLines = 0; hint.textAlignment = .center; hint.font = .systemFont(ofSize: 20, weight: .medium); hint.textColor = .black
        hint.frame = view.bounds; hint.autoresizingMask = [.flexibleWidth, .flexibleHeight]; view.addSubview(hint)
        view.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(next_))); old = UIScreen.main.brightness; UIScreen.main.brightness = 1
    }
    override func viewWillDisappear(_ a: Bool) { UIScreen.main.brightness = old }
    @objc private func next_() { i += 1; hint.isHidden = true; if i >= ColorsVC.count { finish(["seen": i, "all": i]) } else { pic.i = i; pic.setNeedsDisplay() } }
}
final class PatternView: UIView {
    var i = 0
    override init(frame: CGRect) { super.init(frame: frame); contentMode = .redraw; isOpaque = true }
    required init?(coder: NSCoder) { fatalError() }
    override func draw(_ r: CGRect) {
        let c = UIGraphicsGetCurrentContext()!
        if i < 7 { [UIColor.white, .black, .red, .green, .blue, UIColor(white: 0.5, alpha: 1), UIColor(white: 0.12, alpha: 1)][i].setFill(); c.fill(bounds) }
        else if i == 7 { let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor.black.cgColor, UIColor.white.cgColor] as CFArray, locations: nil)!; c.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: bounds.height), options: []) }
        else { UIColor.black.setFill(); c.fill(bounds); UIColor.white.setStroke(); c.setLineWidth(0.5)
            for x in stride(from: CGFloat(0), to: bounds.width, by: 26) { c.move(to: CGPoint(x: x, y: 0)); c.addLine(to: CGPoint(x: x, y: bounds.height)) }
            for y in stride(from: CGFloat(0), to: bounds.height, by: 26) { c.move(to: CGPoint(x: 0, y: y)); c.addLine(to: CGPoint(x: bounds.width, y: y)) }; c.strokePath() }
    }
}

/// كل مربع يصير أخضر لما يستجيب. زر الإنهاء يظهر بعد 4 ثواني بلا لمس.
final class TouchVC: FullVC {
    private let v = TouchView(); private lazy var end = button("إنهاء", #selector(stop)); private var t: Timer?
    override func viewDidLoad() {
        v.frame = view.bounds; v.autoresizingMask = [.flexibleWidth, .flexibleHeight]; view.addSubview(v); view.addSubview(end); end.isHidden = true
        end.centerXAnchor.constraint(equalTo: view.centerXAnchor).isActive = true; end.centerYAnchor.constraint(equalTo: view.centerYAnchor).isActive = true
        v.moved = { [weak self] full in guard let s = self else { return }; s.end.isHidden = true; s.t?.invalidate(); if full { s.stop() } else { s.t = Timer.scheduledTimer(withTimeInterval: 4, repeats: false) { [weak self] _ in self?.end.isHidden = false } } }
        v.moved?(false)
    }
    @objc private func stop() { t?.invalidate(); finish(["cover": v.cover, "fingers": v.fingers]) }
}
final class TouchView: UIView {
    var moved: ((Bool) -> Void)?; private var hit = Set<Int>(); private(set) var fingers = 0; private var active = Set<UITouch>()
    private var cols: Int { max(6, Int(bounds.width / 44)) }; private var rows: Int { max(8, Int(bounds.height / 44)) }
    var cover: Int { Int(Double(hit.count) / Double(cols * rows) * 100) }
    override init(frame: CGRect) { super.init(frame: frame); isMultipleTouchEnabled = true; backgroundColor = UIColor(red: 0.07, green: 0.085, blue: 0.1, alpha: 1); contentMode = .redraw }
    required init?(coder: NSCoder) { fatalError() }
    private func mark(_ ts: Set<UITouch>, _ e: UIEvent?) {
        for t in ts { for p in (e?.coalescedTouches(for: t) ?? [t]).map({ $0.location(in: self) }) where bounds.contains(p) { hit.insert(min(rows - 1, Int(p.y / bounds.height * CGFloat(rows))) * cols + min(cols - 1, Int(p.x / bounds.width * CGFloat(cols)))) } }
        fingers = max(fingers, active.count); setNeedsDisplay(); moved?(hit.count >= cols * rows)
    }
    override func touchesBegan(_ t: Set<UITouch>, with e: UIEvent?) { active.formUnion(t); mark(t, e) }
    override func touchesMoved(_ t: Set<UITouch>, with e: UIEvent?) { mark(t, e) }
    override func touchesEnded(_ t: Set<UITouch>, with e: UIEvent?) { active.subtract(t) }
    override func touchesCancelled(_ t: Set<UITouch>, with e: UIEvent?) { active.subtract(t) }
    override func draw(_ r: CGRect) {
        let w = bounds.width / CGFloat(cols), h = bounds.height / CGFloat(rows)
        for y in 0..<rows { for x in 0..<cols { (hit.contains(y * cols + x) ? UIColor(red: 0.2, green: 0.72, blue: 0.5, alpha: 1) : UIColor(white: 0.2, alpha: 1)).setFill(); UIBezierPath(roundedRect: CGRect(x: CGFloat(x) * w + 1.5, y: CGFloat(y) * h + 1.5, width: w - 3, height: h - 3), cornerRadius: 5).fill() } }
        if hit.isEmpty { let p = NSMutableParagraphStyle(); p.alignment = .center; ("مرّر إصبعك على كل المربعات" as NSString).draw(in: CGRect(x: 0, y: bounds.midY - 60, width: bounds.width, height: 30), withAttributes: [.font: UIFont.systemFont(ofSize: 20, weight: .semibold), .foregroundColor: UIColor.white, .paragraphStyle: p]) }
    }
}

final class CamsVC: FullVC {
    private let s = AVCaptureSession(), q = DispatchQueue(label: "cams"), l = AVCaptureVideoPreviewLayer(), name = UILabel(); private let all = SelfProbe.cameras(); private var i = 0, seen = Set<Int>()
    private lazy var nx = button("العدسة التالية", #selector(next_))
    override func viewDidLoad() {
        view.backgroundColor = .black; l.session = s; l.videoGravity = .resizeAspect; view.layer.addSublayer(l)
        name.font = .systemFont(ofSize: 20, weight: .semibold); name.textColor = .white; name.textAlignment = .center; name.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(name); view.addSubview(nx)
        let g = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([name.topAnchor.constraint(equalTo: g.topAnchor, constant: 12), name.centerXAnchor.constraint(equalTo: g.centerXAnchor), nx.bottomAnchor.constraint(equalTo: g.bottomAnchor, constant: -16), nx.centerXAnchor.constraint(equalTo: g.centerXAnchor)])
        show()
    }
    override func viewDidLayoutSubviews() { super.viewDidLayoutSubviews(); l.frame = view.bounds
        if let c = l.connection, c.isVideoOrientationSupported, let o = view.window?.windowScene?.interfaceOrientation, let v = AVCaptureVideoOrientation(rawValue: o.rawValue) { c.videoOrientation = v } }
    private func show() {
        guard i < all.count else { return finish(["seen": seen.count, "all": all.count]) }
        let (d, n) = all[i]; seen.insert(i); name.text = "\(n)، \(i + 1) من \(all.count)"; nx.setTitle(i + 1 == all.count ? "إنهاء" : "العدسة التالية", for: .normal)
        q.async { self.s.beginConfiguration(); self.s.inputs.forEach { self.s.removeInput($0) }; if let x = try? AVCaptureDeviceInput(device: d), self.s.canAddInput(x) { self.s.addInput(x) }; self.s.commitConfiguration(); if !self.s.isRunning { self.s.startRunning() } }
    }
    @objc private func next_() { i += 1; show() }
    override func viewWillDisappear(_ a: Bool) { q.async { self.s.stopRunning() } }
}
