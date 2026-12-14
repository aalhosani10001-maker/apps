import SwiftUI

/// صور الخط الزمني المصغّرة (منفصلة عن المحرر حتى لا يُعاد رسم الشاشة كلها مع كل صورة)
@MainActor
final class ThumbStore: ObservableObject {
    @Published private(set) var images: [String: CGImage] = [:]
    private var pending: Set<String> = []

    func request(_ reqs: [TimelineView.Tile]) {
        for r in reqs where images[r.key] == nil && !pending.contains(r.key) {
            pending.insert(r.key)
            Task {
                let img = await ThumbnailCache.shared.image(url: r.url, time: r.time)
                pending.remove(r.key)
                if let img { images[r.key] = img }
            }
        }
    }
}

/// الخط الزمني مرسوم في لوحة واحدة: المؤشر ثابت في المنتصف والمقاطع تتحرك تحته.
/// (نسخة سابقة بعناصر منفصلة لكل صورة سببت تعليقاً عند فتح المحرر)
struct TimelineView: View {
    @ObservedObject var m: EditorModel
    /// لمس أيقونة الانتقال بين مقطعين
    var onJunction: (Int) -> Void = { _ in }
    @StateObject private var thumbs = ThumbStore()
    @StateObject private var waves = WaveStore()
    @State private var moveDX: CGFloat = 0
    @State private var tlWidth: CGFloat = 390

    enum DragMode { case scrub(Double), trim(UUID, Bool), item(EditorModel.Selection, EditorModel.ItemEdge), marquee(CGPoint), moveClip(UUID) }
    @State private var drag: DragMode?
    @State private var pinchStart: CGFloat?
    @State private var marquee: CGRect?

    struct Tile { let key: String; let url: URL; let time: Double; let rect: CGRect }
    struct Box { let clip: Clip; let rect: CGRect }
    struct ItemBox { let sel: EditorModel.Selection; let rect: CGRect; let title: String; let color: Color }

    private let rulerH: CGFloat = 22
    private let clipTop: CGFloat = 32
    private let clipH: CGFloat = 58
    private let handleW: CGFloat = 14
    private let rowH: CGFloat = 22
    private var layerTop: CGFloat { clipTop + clipH + 8 }
    private var textTop: CGFloat { layerTop + rowH + 5 }
    private var stickerTop: CGFloat { textTop + rowH + 5 }
    private var audioTop: CGFloat { stickerTop + rowH + 5 }

    var body: some View {
        RenderCount.hit("الخط الزمني")
        return GeometryReader { geo in
            let width = geo.size.width
            let boxes = layoutBoxes(width: width)
            let tiles = visibleTiles(boxes: boxes, width: width)
            let items = itemBoxes(width: width)
            let joints = junctions(boxes: boxes)
            Canvas { ctx, size in
                draw(ctx: ctx, size: size, boxes: boxes, tiles: tiles)
                drawExtras(ctx: ctx, items: items, joints: joints, width: size.width)
                drawMoveGhost(ctx: ctx, boxes: boxes)
                drawPlayhead(ctx: ctx, size: size)
                if let r = marquee {
                    ctx.fill(Path(r), with: .color(Theme.accent.opacity(0.15)))
                    ctx.stroke(Path(r), with: .color(Theme.accent), style: StrokeStyle(lineWidth: 1.5, dash: [5, 3]))
                }
            }
            .contentShape(Rectangle())
            .gesture(dragGesture(boxes: boxes, items: items, joints: joints))
            .simultaneousGesture(
                MagnificationGesture()
                    .onChanged { s in
                        if pinchStart == nil { pinchStart = m.pps }
                        m.pps = min(600, max(8, (pinchStart ?? 60) * s))
                    }
                    .onEnded { _ in pinchStart = nil }
            )
            .background(ScrollWheelCatcher { dx, dy, cmd in
                // عجلة الماوس أو لوحة اللمس: تنقّل بدون ضغط، ومع زر الأوامر تكبير وتصغير
                if cmd {
                    m.zoomTimeline(1 + max(-0.3, min(0.3, dy * 0.01)))
                } else {
                    let d = abs(dx) > abs(dy) ? dx : dy
                    m.pause()
                    m.scrub(to: min(max(0, m.currentTime - Double(d / m.pps)), m.project.duration))
                }
            })
            .task(id: tiles.map(\.key).joined(separator: ",")) { thumbs.request(tiles) }
            .task(id: waveFiles.joined(separator: ",")) { waves.request(waveFiles.map { m.mediaURL($0) }) }
            .onAppear { tlWidth = width }
            .onChange(of: width) { tlWidth = $0 }
        }
        .overlay(alignment: .bottomLeading) { zoomButtons }
    }

    // MARK: الحساب

    /// ملفات الصوت التي نرسم موجتها
    private var waveFiles: [String] {
        var f = m.project.clips.filter { !$0.isPhoto }.map { $0.audioFile ?? $0.fileName }
        f += m.project.audios.map(\.fileName)
        return Array(Set(f)).sorted()
    }

    /// يرسم موجة الصوت داخل مستطيل: x ← زمن داخل الملف
    private func drawWave(ctx: GraphicsContext, peaks: [Float], rect: CGRect, srcStart: Double, speed: Double, width: CGFloat) {
        guard !peaks.isEmpty, rect.width > 2 else { return }
        var path = Path()
        let x0 = max(rect.minX, 0), x1 = min(rect.maxX, width)
        guard x1 > x0 else { return }
        var x = x0
        while x < x1 {
            let t = srcStart + Double((x - rect.minX) / m.pps) * speed
            let i = Int(t * WaveformCache.rate)
            if i >= 0, i < peaks.count {
                let h = max(1, CGFloat(peaks[i]) * rect.height)
                path.addRect(CGRect(x: x, y: rect.maxY - h, width: 1.4, height: h))
            }
            x += 2
        }
        ctx.fill(path, with: .color(.white.opacity(0.75)))
    }

    /// شبح المقطع أثناء سحبه لإعادة الترتيب + مكان الإفلات
    private func drawMoveGhost(ctx: GraphicsContext, boxes: [Box]) {
        guard case .moveClip(let id) = drag, abs(moveDX) > 3, let b = boxes.first(where: { $0.clip.id == id }) else { return }
        let g = b.rect.offsetBy(dx: moveDX, dy: -5)
        ctx.fill(Path(roundedRect: g, cornerRadius: 5), with: .color(.white.opacity(0.35)))
        ctx.stroke(Path(roundedRect: g, cornerRadius: 5), with: .color(Theme.accent), lineWidth: 2)
        let others = boxes.filter { $0.clip.id != id }
        let k = others.filter { $0.rect.midX < g.midX }.count
        let x = k == 0 ? (others.first?.rect.minX ?? g.minX) : others[k - 1].rect.maxX
        ctx.fill(Path(CGRect(x: x - 1.5, y: clipTop - 4, width: 3, height: clipH + 8)), with: .color(Theme.accent))
    }

    private func originX(_ width: CGFloat) -> CGFloat { width / 2 - CGFloat(m.currentTime) * m.pps }

    private func layoutBoxes(width: CGFloat) -> [Box] {
        let ox = originX(width)
        let lay = m.layout()
        return m.project.clips.compactMap { c in
            guard let l = lay[c.id] else { return nil }
            return Box(clip: c, rect: CGRect(x: ox + CGFloat(l.x) * m.pps, y: clipTop,
                                             width: max(3, CGFloat(l.w) * m.pps), height: clipH))
        }
    }

    private func visibleTiles(boxes: [Box], width: CGFloat) -> [Tile] {
        let tileW = clipH * 0.8
        var out: [Tile] = []
        for b in boxes where b.rect.maxX > 0 && b.rect.minX < width {
            let url = m.mediaURL(b.clip.fileName)
            let count = max(1, Int(ceil(b.rect.width / tileW)))
            let first = max(0, Int((-b.rect.minX) / tileW) - 1)
            let last = min(count - 1, Int((width - b.rect.minX) / tileW) + 1)
            guard first <= last else { continue }
            for i in first...last {
                let t = min(b.clip.end, b.clip.start + (Double(i) + 0.5) * Double(tileW / m.pps) * b.clip.speed)
                out.append(Tile(key: ThumbnailCache.key(url, t), url: url, time: t,
                                rect: CGRect(x: b.rect.minX + CGFloat(i) * tileW, y: clipTop, width: tileW, height: clipH)))
            }
        }
        return out
    }

    // MARK: الرسم

    private func draw(ctx: GraphicsContext, size: CGSize, boxes: [Box], tiles: [Tile]) {
        RenderCount.hit("لوحة")
        let ox = originX(size.width)
        drawRuler(ctx: ctx, size: size, ox: ox)

        for b in boxes {
            let shape = Path(roundedRect: b.rect, cornerRadius: 5)
            ctx.fill(shape, with: .color(Theme.panel2))
            var clipCtx = ctx
            clipCtx.clip(to: shape)
            for t in tiles where t.rect.intersects(b.rect) {
                guard let img = thumbs.images[t.key] else { continue }
                clipCtx.draw(Image(decorative: img, scale: 1), in: fillRect(image: img, into: t.rect))
            }
            if !b.clip.isPhoto, b.clip.volume > 0, let pk = waves.peaks[b.clip.audioFile ?? b.clip.fileName] {
                let strip = CGRect(x: b.rect.minX, y: b.rect.maxY - 16, width: b.rect.width, height: 16)
                clipCtx.fill(Path(strip), with: .color(.black.opacity(0.45)))
                drawWave(ctx: clipCtx, peaks: pk, rect: strip.insetBy(dx: 0, dy: 1), srcStart: b.clip.start, speed: b.clip.speed, width: size.width)
            }
            var tags: [String] = []
            if abs(b.clip.speed - 1) > 0.001 { tags.append(String(format: "×%g", b.clip.speed)) }
            if b.clip.volume == 0, !b.clip.isPhoto { tags.append("صامت") }
            if !b.clip.color.isIdentity { tags.append("ألوان") }
            if b.clip.hasFrameEdit { tags.append("إطار") }
            if b.clip.hasAI { tags.append("ذكاء") }
            if !tags.isEmpty, b.rect.width > 40 {
                clipCtx.draw(label(tags.joined(separator: " ")),
                             at: CGPoint(x: b.rect.minX + 5, y: b.rect.minY + 4), anchor: .topLeading)
            }
            if b.rect.width > 44 {
                clipCtx.draw(label(formatSeconds(b.clip.duration)),
                             at: CGPoint(x: b.rect.minX + 5, y: b.rect.maxY - 4), anchor: .bottomLeading)
            }
            let selected = m.selectedID == b.clip.id
            let inMulti = m.multi.contains(.clip(b.clip.id))
            if inMulti { ctx.fill(shape, with: .color(Theme.accent.opacity(0.22))) }
            ctx.stroke(shape, with: .color(selected || inMulti ? (inMulti ? Theme.accent : .white) : .black.opacity(0.6)),
                       lineWidth: selected || inMulti ? 2.5 : 1)
            if selected {
                for leading in [true, false] {
                    let r = handleRect(b.rect, leading: leading)
                    ctx.fill(Path(roundedRect: r, cornerRadius: 4), with: .color(.white))
                    var p = Path()
                    let cx = r.midX, cy = r.midY, d: CGFloat = leading ? 2.5 : -2.5
                    p.move(to: CGPoint(x: cx + d, y: cy - 6))
                    p.addLine(to: CGPoint(x: cx - d, y: cy))
                    p.addLine(to: CGPoint(x: cx + d, y: cy + 6))
                    ctx.stroke(p, with: .color(.black), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                }
            }
        }
    }

    private func drawPlayhead(ctx: GraphicsContext, size: CGSize) {
        let px = size.width / 2
        ctx.fill(Path(CGRect(x: px - 1, y: rulerH - 2, width: 2, height: audioTop + rowH - rulerH + 6)), with: .color(.white))
        ctx.fill(Path(ellipseIn: CGRect(x: px - 4, y: rulerH - 6, width: 8, height: 8)), with: .color(.white))
    }

    private func label(_ s: String) -> Text {
        Text(s).font(.system(size: 9, weight: .semibold)).foregroundColor(.white)
    }

    private func fillRect(image: CGImage, into r: CGRect) -> CGRect {
        let iw = CGFloat(image.width), ih = CGFloat(image.height)
        guard iw > 0, ih > 0 else { return r }
        let s = max(r.width / iw, r.height / ih)
        let w = iw * s, h = ih * s
        return CGRect(x: r.midX - w / 2, y: r.midY - h / 2, width: w, height: h)
    }

    private func handleRect(_ r: CGRect, leading: Bool) -> CGRect {
        CGRect(x: leading ? r.minX - handleW : r.maxX, y: r.minY, width: handleW, height: r.height)
    }

    private func drawRuler(ctx: GraphicsContext, size: CGSize, ox: CGFloat) {
        let steps: [Double] = [0.5, 1, 2, 5, 10, 15, 30, 60, 120, 300]
        let step = steps.first { CGFloat($0) * m.pps >= 70 } ?? 600
        let duration = m.project.duration
        let t0 = max(0, floor(Double(-ox / m.pps) / step) * step)
        let t1 = min(duration + step, Double((size.width - ox) / m.pps) + step)
        var t = t0
        var n = 0
        while t <= t1, n < 400 {
            let x = ox + CGFloat(t) * m.pps
            ctx.fill(Path(CGRect(x: x, y: rulerH - 6, width: 1, height: 6)), with: .color(.white.opacity(0.5)))
            ctx.draw(Text(formatTime(t)).font(.system(size: 9)).foregroundColor(.white.opacity(0.55)),
                     at: CGPoint(x: x, y: rulerH - 14))
            let mid = ox + CGFloat(t + step / 2) * m.pps
            ctx.fill(Path(CGRect(x: mid, y: rulerH - 3, width: 1, height: 3)), with: .color(.white.opacity(0.3)))
            t += step
            n += 1
        }
    }

    // MARK: اللمس

    private func dragGesture(boxes: [Box], items: [ItemBox], joints: [(Int, CGRect)]) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { v in
                if drag == nil { drag = startMode(v.startLocation, boxes: boxes, items: items) }
                switch drag {
                case .scrub(let start):
                    if abs(v.translation.width) > 3 {
                        m.scrub(to: start - Double(v.translation.width / m.pps))
                    }
                case .trim(let id, let leading):
                    m.trimChanged(id: id, leading: leading, dx: v.translation.width)
                case .item(let s, let edge):
                    m.itemDragChanged(s, edge: edge, dx: v.translation.width)
                case .moveClip:
                    moveDX = v.translation.width
                case .marquee(let s):
                    marquee = CGRect(x: min(s.x, v.location.x), y: min(s.y, v.location.y),
                                     width: abs(v.location.x - s.x), height: abs(v.location.y - s.y))
                case .none: break
                }
            }
            .onEnded { v in
                switch drag {
                case .trim: m.trimEnded()
                case .item: m.itemDragEnded()
                case .moveClip(let id):
                    if abs(v.translation.width) < 4, abs(v.translation.height) < 4 {
                        tap(v.location, boxes: boxes, items: items, joints: joints)
                    } else if let b = boxes.first(where: { $0.clip.id == id }) {
                        let mid = b.rect.midX + v.translation.width
                        let others = boxes.filter { $0.clip.id != id }
                        m.moveClip(id, to: others.filter { $0.rect.midX < mid }.count)
                    }
                    moveDX = 0
                case .marquee:
                    if let r = marquee, r.width > 6 || r.height > 6 {
                        // تحديد كل ما يلمسه المستطيل
                        var picked: [EditorModel.Selection] = boxes.filter { $0.rect.intersects(r) }.map { .clip($0.clip.id) }
                        picked += items.filter { $0.rect.intersects(r) }.map(\.sel)
                        m.setMulti(picked, adding: Platform.commandHeld)
                    } else {
                        tap(v.location, boxes: boxes, items: items, joints: joints)
                    }
                    marquee = nil
                case .scrub:
                    // لمسة بدون سحب = تحديد عنصر أو فتح انتقال
                    if abs(v.translation.width) < 4, abs(v.translation.height) < 4 {
                        tap(v.location, boxes: boxes, items: items, joints: joints)
                    }
                case .none: break
                }
                drag = nil
            }
    }

    private func startMode(_ p: CGPoint, boxes: [Box], items: [ItemBox]) -> DragMode {
        if let sel = boxes.first(where: { $0.clip.id == m.selectedID }) {
            for leading in [true, false]
            where handleRect(sel.rect, leading: leading).insetBy(dx: -10, dy: -6).contains(p) {
                return .trim(sel.clip.id, leading)
            }
        }
        // سحب المقطع المحدد من وسطه = تغيير ترتيبه
        if let sel = boxes.first(where: { $0.clip.id == m.selectedID }), m.multi.isEmpty, sel.rect.contains(p),
           p.x > sel.rect.minX + 12, p.x < sel.rect.maxX - 12 {
            return .moveClip(sel.clip.id)
        }
        // سحب طرف أي مقطع مباشرة (يحدده ويقصه بدون خطوة تحديد منفصلة)
        if p.y >= clipTop - 4, p.y <= clipTop + clipH + 4 {
            for b in boxes {
                if p.x >= b.rect.minX - 2, p.x <= b.rect.minX + 12, b.rect.width > 30 {
                    m.sel = .clip(b.clip.id); return .trim(b.clip.id, true)
                }
                if p.x <= b.rect.maxX + 2, p.x >= b.rect.maxX - 12, b.rect.width > 30 {
                    m.sel = .clip(b.clip.id); return .trim(b.clip.id, false)
                }
            }
        }
        if let it = items.first(where: { $0.sel == m.sel }) {
            let r = it.rect
            if CGRect(x: r.minX - 16, y: r.minY - 4, width: 22, height: r.height + 8).contains(p) { return .item(it.sel, .leading) }
            if CGRect(x: r.maxX - 6, y: r.minY - 4, width: 22, height: r.height + 8).contains(p) { return .item(it.sel, .trailing) }
            if r.contains(p) { return .item(it.sel, .move) }
        }
        // سحب في مكان فارغ = مستطيل تحديد (على الماك دائماً، وعلى الجوال في وضع التحديد)
        #if os(macOS)
        let canMarquee = true
        #else
        let canMarquee = m.multiMode
        #endif
        if canMarquee, p.y > rulerH,
           !boxes.contains(where: { $0.rect.contains(p) }), !items.contains(where: { $0.rect.contains(p) }) {
            return .marquee(p)
        }
        if m.multiMode, p.y > rulerH { return .marquee(p) }
        return .scrub(m.currentTime)
    }

    private func tap(_ p: CGPoint, boxes: [Box], items: [ItemBox], joints: [(Int, CGRect)]) {
        if let j = joints.first(where: { $0.1.insetBy(dx: -6, dy: -6).contains(p) }) {
            onJunction(j.0)
            return
        }
        let adding = Platform.commandHeld || m.multiMode
        if let it = items.first(where: { $0.rect.contains(p) }) {
            if adding { m.toggleInMulti(it.sel); return }
            m.multi = []
            m.sel = m.sel == it.sel ? nil : it.sel
            return
        }
        if let hit = boxes.last(where: { $0.rect.contains(p) }) {
            if adding { m.toggleInMulti(.clip(hit.clip.id)); return }
            m.multi = []
            m.selectedID = m.selectedID == hit.clip.id ? nil : hit.clip.id
        } else if !adding {
            m.multi = []
            m.sel = nil
        }
    }

    // MARK: صفوف النصوص والموسيقى والانتقالات

    private func itemBoxes(width: CGFloat) -> [ItemBox] {
        let ox = originX(width)
        var out: [ItemBox] = []
        for t in m.project.texts {
            out.append(ItemBox(sel: .text(t.id),
                               rect: CGRect(x: ox + CGFloat(t.start) * m.pps, y: textTop, width: max(6, CGFloat(t.duration) * m.pps), height: rowH),
                               title: t.text, color: Color(red: 0.55, green: 0.35, blue: 0.95)))
        }
        for s in m.project.stickers {
            out.append(ItemBox(sel: .sticker(s.id),
                               rect: CGRect(x: ox + CGFloat(s.start) * m.pps, y: stickerTop, width: max(6, CGFloat(s.duration) * m.pps), height: rowH),
                               title: "▣ ملصق", color: Color(red: 0.95, green: 0.55, blue: 0.15)))
        }
        for l in m.project.layers {
            out.append(ItemBox(sel: .layer(l.id),
                               rect: CGRect(x: ox + CGFloat(l.start) * m.pps, y: layerTop, width: max(6, CGFloat(l.duration) * m.pps), height: rowH),
                               title: "▤ طبقة " + l.name, color: Color(red: 0.2, green: 0.45, blue: 0.95)))
        }
        for a in m.project.audios {
            out.append(ItemBox(sel: .audio(a.id),
                               rect: CGRect(x: ox + CGFloat(a.start) * m.pps, y: audioTop, width: max(6, CGFloat(a.duration) * m.pps), height: rowH),
                               title: "♪ " + a.name, color: Color(red: 0.15, green: 0.65, blue: 0.4)))
        }
        return out
    }

    private func junctions(boxes: [Box]) -> [(Int, CGRect)] {
        guard boxes.count > 1 else { return [] }
        let ps = m.project.placements
        var out: [(Int, CGRect)] = []
        for i in 0..<(boxes.count - 1) where i < ps.count {
            let mid = (boxes[i].rect.maxX + boxes[i + 1].rect.minX) / 2
            out.append((i, CGRect(x: mid - 11, y: clipTop + clipH / 2 - 11, width: 22, height: 22)))
        }
        return out
    }

    private func drawExtras(ctx: GraphicsContext, items: [ItemBox], joints: [(Int, CGRect)], width: CGFloat) {
        for (i, r) in joints {
            let kind = m.project.clips[i].transition.kind
            ctx.fill(Path(roundedRect: r, cornerRadius: 5), with: .color(kind == .none ? .white.opacity(0.85) : Theme.accent))
            var img = ctx.resolve(Image(systemName: kind == .none ? "plus" : kind.icon))
            img.shading = .color(.black)
            ctx.draw(img, in: r.insetBy(dx: 5, dy: 5))
        }
        for it in items {
            let path = Path(roundedRect: it.rect, cornerRadius: 4)
            ctx.fill(path, with: .color(it.color.opacity(0.85)))
            var c = ctx
            c.clip(to: path)
            if case .audio(let aid) = it.sel, let a = m.project.audios.first(where: { $0.id == aid }), let pk = waves.peaks[a.fileName] {
                drawWave(ctx: c, peaks: pk, rect: it.rect.insetBy(dx: 0, dy: 2), srcStart: a.sourceStart, speed: 1, width: width)
            }
            c.draw(Text(it.title).font(.system(size: 10, weight: .semibold)).foregroundColor(.white),
                   at: CGPoint(x: it.rect.minX + 6, y: it.rect.midY), anchor: .leading)
            if m.multi.contains(it.sel) {
                ctx.stroke(path, with: .color(Theme.accent), lineWidth: 2.5)
            }
            if it.sel == m.sel {
                ctx.stroke(path, with: .color(.white), lineWidth: 2)
                for r in [CGRect(x: it.rect.minX - 8, y: it.rect.minY, width: 8, height: it.rect.height),
                          CGRect(x: it.rect.maxX, y: it.rect.minY, width: 8, height: it.rect.height)] {
                    ctx.fill(Path(roundedRect: r, cornerRadius: 3), with: .color(.white))
                }
            }
        }
    }

    private var zoomButtons: some View {
        HStack(spacing: 14) {
            Button { m.pps = max(8, m.pps / 1.5) } label: { Image(systemName: "minus.magnifyingglass") }
            Button { m.pps = min(600, m.pps * 1.5) } label: { Image(systemName: "plus.magnifyingglass") }
            Button { m.pps = min(600, max(8, tlWidth * 0.85 / CGFloat(max(1, m.project.duration)))) } label: {
                Image(systemName: "arrow.left.and.right.square")
            }
        }
        .buttonStyle(.plain)
        .font(.system(size: 14))
        .foregroundStyle(Theme.text2)
        .padding(.horizontal, 12).padding(.bottom, 6)
    }
}
