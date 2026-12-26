import AppKit
import AVFoundation

/// النوافذ اللي تحتاج الجهاز نفسه: ألوان الشاشة، لوحة اللمس، الكاميرا، والتقاط الأزرار
final class TestWindows: NSObject {
    static let shared = TestWindows()
    typealias Reply = ([String: Any]) -> Void
    private var win: NSWindow?, monitor: Any?, session: AVCaptureSession?, keyReply: Reply?

    static var builtIn: NSScreen? {
        NSScreen.screens.first { CGDisplayIsBuiltin(($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0) != 0 } ?? NSScreen.main
    }
    private func full(_ v: NSView) {
        close(); guard let s = TestWindows.builtIn else { return }
        let w = KeyWindow(contentRect: s.frame, styleMask: .borderless, backing: .buffered, defer: false)
        w.level = .screenSaver; w.isReleasedWhenClosed = false; w.backgroundColor = .black; w.contentView = v; w.setFrame(s.frame, display: true)
        NSApp.activate(ignoringOtherApps: true); w.makeKeyAndOrderFront(nil); w.makeFirstResponder(v); win = w
    }
    func close() { win?.orderOut(nil); win = nil; NSCursor.unhide(); session?.stopRunning(); session = nil }

    func screen(_ reply: @escaping Reply) {
        let v = ColorView(); v.done = { n in self.close(); reply(["done": true, "seen": n, "all": ColorView.count]) }
        full(v); NSCursor.hide()
    }
    func trackpad(_ reply: @escaping Reply) {
        let v = PadView(); v.done = { d in self.close(); reply(d.merging(["done": true]) { $1 }) }
        full(v)
    }
    func camera(_ reply: @escaping Reply) {
        Sound.access(.video) { ok in
            guard ok else { return reply(["err": "denied"]) }
            guard let d = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .unspecified) ?? AVCaptureDevice.default(for: .video),
                  let i = try? AVCaptureDeviceInput(device: d) else { return reply(["err": "none"]) }
            let s = AVCaptureSession(); s.sessionPreset = .high; guard s.canAddInput(i) else { return reply(["err": "busy"]) }; s.addInput(i)
            let v = CameraView(s); v.done = { self.close(); reply(["done": true]) }
            self.full(v); self.session = s; DispatchQueue.global().async { s.startRunning() }
            let z = CMVideoFormatDescriptionGetDimensions(d.activeFormat.formatDescription)
            reply(["name": d.localizedName, "w": z.width, "h": z.height])
        }
    }
    /// كل زر يُرسل رقمه، ولا ينفّذ عمله أثناء الاختبار
    func keys(_ on: Bool, _ reply: Reply?) {
        if let m = monitor { NSEvent.removeMonitor(m); monitor = nil }
        keyReply = reply; guard on, let r = reply else { return }
        NSApp.activate(ignoringOtherApps: true)
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged, .systemDefined]) { e in
            if e.type == .systemDefined {
                guard e.subtype.rawValue == 8 else { return e }
                r(["media": (e.data1 & 0xFFFF0000) >> 16, "down": (e.data1 & 0xFF00) >> 8 == 0x0A]); return e
            }
            r(["code": Int(e.keyCode), "down": e.type != .keyUp]); return nil
        }
    }
}

final class KeyWindow: NSWindow { override var canBecomeKey: Bool { true } }

private func label(_ s: String, _ r: NSRect, _ color: NSColor, size: CGFloat = 20) {
    let p = NSMutableParagraphStyle(); p.alignment = .center; p.baseWritingDirection = .rightToLeft
    (s as NSString).draw(in: r, withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: .medium), .foregroundColor: color, .paragraphStyle: p])
}

final class ColorView: NSView {
    static let count = 9
    var done: ((Int) -> Void)?; private var i = 0, hint = true
    override var acceptsFirstResponder: Bool { true }
    override func viewDidMoveToWindow() { hideHint() }
    private func hideHint() { DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in self?.hint = false; self?.needsDisplay = true } }
    private func next(_ d: Int) { i = max(0, i + d); if i >= ColorView.count { done?(i) } else { hint = false; needsDisplay = true } }
    override func mouseDown(with e: NSEvent) { next(1) }
    override func keyDown(with e: NSEvent) {
        switch e.keyCode { case 53: done?(i + 1); case 123, 126: next(-1); default: next(1) } }
    override func draw(_ r: NSRect) {
        let b = bounds
        if i < 7 { [NSColor.white, .black, .red, .green, .blue, NSColor(white: 0.5, alpha: 1), NSColor(white: 0.12, alpha: 1)][i].setFill(); b.fill() }
        else if i == 7 { NSGradient(starting: .black, ending: .white)?.draw(in: b, angle: 0) }
        else {
            NSColor.black.setFill(); b.fill(); NSColor.white.setStroke(); let p = NSBezierPath(); p.lineWidth = 1
            for x in stride(from: 0.5, to: b.width, by: 40) { p.move(to: NSPoint(x: x, y: 0)); p.line(to: NSPoint(x: x, y: b.height)) }
            for y in stride(from: 0.5, to: b.height, by: 40) { p.move(to: NSPoint(x: 0, y: y)); p.line(to: NSPoint(x: b.width, y: y)) }
            p.stroke()
        }
        if hint && i == 0 { label("دوّر على نقطة أو خط أو بقعة. اضغط أي زر للون التالي، وزر الخروج للإنهاء", NSRect(x: 0, y: b.midY - 20, width: b.width, height: 40), .black) }
    }
}

/// خريطة لوحة اللمس: يعلّم المربعات اللي وصلها الإصبع فعلاً
final class PadView: NSView {
    static let cols = 14, rows = 9
    var done: (([String: Any]) -> Void)?
    private var hit = Set<Int>(), clicks = Set<Int>(), right = false, scroll = false, force = false, fingers: [NSPoint] = [], maxFingers = 0
    override var acceptsFirstResponder: Bool { true }
    override init(frame: NSRect) { super.init(frame: frame); allowedTouchTypes = [.indirect]; wantsRestingTouches = true }
    required init?(coder: NSCoder) { fatalError() }
    private func track(_ e: NSEvent) {
        let t = e.touches(matching: .touching, in: self); fingers = t.map { $0.normalizedPosition }; maxFingers = max(maxFingers, t.count)
        for p in fingers { hit.insert(cell(p)) }; needsDisplay = true
    }
    private func cell(_ p: NSPoint) -> Int { min(PadView.rows - 1, max(0, Int(p.y * CGFloat(PadView.rows)))) * PadView.cols + min(PadView.cols - 1, max(0, Int(p.x * CGFloat(PadView.cols)))) }
    override func touchesBegan(with e: NSEvent) { track(e) }
    override func touchesMoved(with e: NSEvent) { track(e) }
    override func touchesEnded(with e: NSEvent) { track(e) }
    override func touchesCancelled(with e: NSEvent) { track(e) }
    override func mouseDown(with e: NSEvent) { if let p = fingers.first { clicks.insert(p.x < 0.33 ? 0 : p.x > 0.66 ? 2 : 1) } else { clicks.insert(1) }; needsDisplay = true }
    override func rightMouseDown(with e: NSEvent) { right = true; needsDisplay = true }
    override func scrollWheel(with e: NSEvent) { scroll = true; needsDisplay = true }
    override func pressureChange(with e: NSEvent) { if e.stage >= 2 { force = true; needsDisplay = true } }
    override func keyDown(with e: NSEvent) {
        if [53, 36, 49].contains(e.keyCode) { done?(["cover": Int(Double(hit.count) / Double(PadView.cols * PadView.rows) * 100), "clicks": clicks.count, "right": right, "scroll": scroll, "force": force, "fingers": maxFingers]) } }
    override func draw(_ r: NSRect) {
        NSColor(red: 0.07, green: 0.085, blue: 0.1, alpha: 1).setFill(); bounds.fill()
        let w = min(bounds.width * 0.62, bounds.height * 0.95), h = w * 0.63, o = NSPoint(x: bounds.midX - w / 2, y: bounds.midY - h / 2 + 10)
        let cw = w / CGFloat(PadView.cols), ch = h / CGFloat(PadView.rows)
        for y in 0..<PadView.rows { for x in 0..<PadView.cols {
            (hit.contains(y * PadView.cols + x) ? NSColor(red: 0.2, green: 0.72, blue: 0.5, alpha: 1) : NSColor(white: 0.2, alpha: 1)).setFill()
            NSBezierPath(roundedRect: NSRect(x: o.x + CGFloat(x) * cw + 2, y: o.y + CGFloat(y) * ch + 2, width: cw - 4, height: ch - 4), xRadius: 5, yRadius: 5).fill()
        } }
        NSColor.white.setFill(); for p in fingers { NSBezierPath(ovalIn: NSRect(x: o.x + p.x * w - 14, y: o.y + p.y * h - 14, width: 28, height: 28)).fill() }
        label("مرّر إصبعك على كل لوحة اللمس حتى تصير خضراء", NSRect(x: 0, y: o.y + h + 26, width: bounds.width, height: 34), .white, size: 24)
        let m = [("ضغطة يسار ووسط ويمين \(clicks.count) من 3", clicks.count == 3), ("ضغطة بإصبعين", right), ("تمرير بإصبعين", scroll), ("ضغطة قوية", force)]
        let s = m.map { ($0.1 ? "✓ " : "○ ") + $0.0 }.joined(separator: "     ")
        label(s, NSRect(x: 0, y: o.y - 50, width: bounds.width, height: 30), .white, size: 18)
        label("لما تخلص اضغط زر المسافة", NSRect(x: 0, y: o.y - 88, width: bounds.width, height: 28), NSColor(white: 0.7, alpha: 1), size: 16)
    }
}

final class CameraView: NSView {
    var done: (() -> Void)?; private let layerV: AVCaptureVideoPreviewLayer
    init(_ s: AVCaptureSession) { layerV = AVCaptureVideoPreviewLayer(session: s); super.init(frame: .zero); wantsLayer = true; layer?.backgroundColor = .black; layerV.videoGravity = .resizeAspect; layer?.addSublayer(layerV)
        let t = NSTextField(labelWithString: "تأكد أن الصورة واضحة بلا بقع أو خطوط، ثم اضغط أي زر"); t.font = .systemFont(ofSize: 20, weight: .medium); t.textColor = .white; t.alignment = .center
        t.autoresizingMask = [.width]; t.frame = NSRect(x: 0, y: 24, width: 10, height: 30); addSubview(t); hintV = t }
    private var hintV: NSTextField?
    required init?(coder: NSCoder) { fatalError() }
    override var acceptsFirstResponder: Bool { true }
    override func layout() { super.layout(); layerV.frame = bounds; hintV?.frame = NSRect(x: 0, y: 24, width: bounds.width, height: 30) }
    override func keyDown(with e: NSEvent) { done?() }
    override func mouseDown(with e: NSEvent) { done?() }
}
