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
    @StateObject private var thumbs = ThumbStore()

    enum DragMode { case scrub(Double), trim(UUID, Bool) }
    @State private var drag: DragMode?
    @State private var pinchStart: CGFloat?

    struct Tile { let key: String; let url: URL; let time: Double; let rect: CGRect }
    struct Box { let clip: Clip; let rect: CGRect }

    private let rulerH: CGFloat = 22
    private let clipTop: CGFloat = 32
    private let clipH: CGFloat = 58
    private let handleW: CGFloat = 14

    var body: some View {
        RenderCount.hit("الخط الزمني")
        return GeometryReader { geo in
            let width = geo.size.width
            let boxes = layoutBoxes(width: width)
            let tiles = visibleTiles(boxes: boxes, width: width)
            Canvas { ctx, size in
                draw(ctx: ctx, size: size, boxes: boxes, tiles: tiles)
            }
            .contentShape(Rectangle())
            .gesture(dragGesture(boxes: boxes, width: width))
            .simultaneousGesture(
                MagnificationGesture()
                    .onChanged { s in
                        if pinchStart == nil { pinchStart = m.pps }
                        m.pps = min(600, max(8, (pinchStart ?? 60) * s))
                    }
                    .onEnded { _ in pinchStart = nil }
            )
            .task(id: tiles.map(\.key).joined(separator: ",")) { thumbs.request(tiles) }
        }
        .overlay(alignment: .bottomLeading) { zoomButtons }
    }

    // MARK: الحساب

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
            var tags: [String] = []
            if abs(b.clip.speed - 1) > 0.001 { tags.append(String(format: "×%g", b.clip.speed)) }
            if b.clip.volume == 0 { tags.append("صامت") }
            if !tags.isEmpty, b.rect.width > 40 {
                clipCtx.draw(label(tags.joined(separator: " ")),
                             at: CGPoint(x: b.rect.minX + 5, y: b.rect.minY + 4), anchor: .topLeading)
            }
            if b.rect.width > 44 {
                clipCtx.draw(label(formatSeconds(b.clip.duration)),
                             at: CGPoint(x: b.rect.minX + 5, y: b.rect.maxY - 4), anchor: .bottomLeading)
            }
            let selected = m.selectedID == b.clip.id
            ctx.stroke(shape, with: .color(selected ? .white : .black.opacity(0.6)), lineWidth: selected ? 2 : 1)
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
        let px = size.width / 2
        ctx.fill(Path(CGRect(x: px - 1, y: rulerH - 2, width: 2, height: clipH + 26)), with: .color(.white))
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

    private func dragGesture(boxes: [Box], width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { v in
                if drag == nil {
                    drag = .scrub(m.currentTime)
                    if let sel = boxes.first(where: { $0.clip.id == m.selectedID }) {
                        for leading in [true, false]
                        where handleRect(sel.rect, leading: leading).insetBy(dx: -10, dy: -6).contains(v.startLocation) {
                            drag = .trim(sel.clip.id, leading)
                        }
                    }
                }
                switch drag {
                case .scrub(let start):
                    if abs(v.translation.width) > 3 {
                        m.scrub(to: start - Double(v.translation.width / m.pps))
                    }
                case .trim(let id, let leading):
                    m.trimChanged(id: id, leading: leading, dx: v.translation.width)
                case .none: break
                }
            }
            .onEnded { v in
                switch drag {
                case .trim: m.trimEnded()
                case .scrub:
                    // لمسة بدون سحب = تحديد أو إلغاء تحديد مقطع
                    if abs(v.translation.width) < 4, abs(v.translation.height) < 4 {
                        if let hit = boxes.first(where: { $0.rect.contains(v.location) }) {
                            m.selectedID = m.selectedID == hit.clip.id ? nil : hit.clip.id
                        } else {
                            m.selectedID = nil
                        }
                    }
                case .none: break
                }
                drag = nil
            }
    }

    private var zoomButtons: some View {
        HStack(spacing: 14) {
            Button { m.pps = max(8, m.pps / 1.5) } label: { Image(systemName: "minus.magnifyingglass") }
            Button { m.pps = min(600, m.pps * 1.5) } label: { Image(systemName: "plus.magnifyingglass") }
        }
        .buttonStyle(.plain)
        .font(.system(size: 14))
        .foregroundStyle(Theme.text2)
        .padding(.horizontal, 12).padding(.bottom, 6)
    }
}
