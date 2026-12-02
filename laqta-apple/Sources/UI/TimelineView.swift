import SwiftUI

/// الخط الزمني: المؤشر ثابت في المنتصف والمقاطع تتحرك تحته (من اليسار لليمين دائماً).
struct TimelineView: View {
    @ObservedObject var m: EditorModel
    @State private var dragStart: Double?
    @State private var pinchStart: CGFloat?

    private let clipH: CGFloat = 58
    private let rulerH: CGFloat = 22

    var body: some View {
        RenderCount.hit("الخط الزمني")
        return GeometryReader { geo in
            let center = geo.size.width / 2
            let originX = center - CGFloat(m.currentTime) * m.pps
            let lay = m.layout()
            ZStack(alignment: .topLeading) {
                Color.black.opacity(0.001)
                    .contentShape(Rectangle())
                    .onTapGesture { m.selectedID = nil }

                RulerView(originX: originX, pps: m.pps, duration: m.project.duration)
                    .frame(width: geo.size.width, height: rulerH)
                    .allowsHitTesting(false)

                ForEach(m.project.clips) { clip in
                    if let l = lay[clip.id] {
                        let x = originX + CGFloat(l.x) * m.pps
                        let w = max(3, CGFloat(l.w) * m.pps)
                        ClipStrip(m: m, clip: clip, x: x, width: w, height: clipH, viewWidth: geo.size.width)
                            .frame(width: w, height: clipH)
                            .offset(x: x, y: rulerH + 10)
                    }
                }

                // المؤشر
                Rectangle()
                    .fill(Color.white)
                    .frame(width: 2, height: clipH + 26)
                    .offset(x: center - 1, y: rulerH - 2)
                    .allowsHitTesting(false)

                zoomButtons
                    .offset(x: geo.size.width - 74, y: rulerH + clipH + 16)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 3)
                    .onChanged { v in
                        if dragStart == nil { dragStart = m.currentTime }
                        m.scrub(to: (dragStart ?? 0) - Double(v.translation.width / m.pps))
                    }
                    .onEnded { _ in dragStart = nil }
            )
            .simultaneousGesture(
                MagnificationGesture()
                    .onChanged { s in
                        if pinchStart == nil { pinchStart = m.pps }
                        m.pps = min(600, max(8, (pinchStart ?? 60) * s))
                    }
                    .onEnded { _ in pinchStart = nil }
            )
        }
        .clipped()
        .ltr()
    }

    private var zoomButtons: some View {
        HStack(spacing: 6) {
            Button { m.pps = max(8, m.pps / 1.5) } label: { Image(systemName: "minus.magnifyingglass") }
            Button { m.pps = min(600, m.pps * 1.5) } label: { Image(systemName: "plus.magnifyingglass") }
        }
        .buttonStyle(.plain)
        .font(.system(size: 14))
        .foregroundStyle(Theme.text2)
        .frame(width: 64, height: 24)
    }
}

/// شريط مقطع واحد: صور مصغّرة، مدة، ومقابض القص عند التحديد.
struct ClipStrip: View {
    @ObservedObject var m: EditorModel
    let clip: Clip
    let x: CGFloat
    let width: CGFloat
    let height: CGFloat
    let viewWidth: CGFloat

    private var selected: Bool { m.selectedID == clip.id }
    private var tileW: CGFloat { height * 0.8 }

    var body: some View {
        let _ = RenderCount.hit("مقطع")
        let url = m.mediaURL(clip.fileName)
        let count = max(1, Int(ceil(width / tileW)))
        let first = max(0, Int((-x) / tileW) - 1)
        let last = min(count - 1, Int((viewWidth - x) / tileW) + 1)
        ZStack(alignment: .topLeading) {
            Theme.panel2
            if first <= last {
                ForEach(first...last, id: \.self) { i in
                    let t = clip.start + (Double(i) + 0.5) * Double(tileW / m.pps) * clip.speed
                    ThumbTile(url: url, time: min(t, clip.end))
                        .frame(width: tileW, height: height)
                        .offset(x: CGFloat(i) * tileW)
                }
            }
            badges
        }
        .frame(width: width, height: height, alignment: .topLeading)
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .overlay(
            RoundedRectangle(cornerRadius: 5)
                .stroke(selected ? Color.white : Color.black.opacity(0.6), lineWidth: selected ? 2 : 1)
        )
        .overlay(alignment: .leading) { if selected { handle(leading: true).offset(x: -14) } }
        .overlay(alignment: .trailing) { if selected { handle(leading: false).offset(x: 14) } }
        .contentShape(Rectangle())
        .onTapGesture { m.selectedID = selected ? nil : clip.id }
    }

    private var badges: some View {
        VStack(alignment: .leading) {
            HStack(spacing: 4) {
                if abs(clip.speed - 1) > 0.001 { tag(String(format: "×%g", clip.speed)) }
                if clip.volume == 0 { tag(nil, icon: "speaker.slash.fill") }
            }
            Spacer(minLength: 0)
            if width > 44 { tag(formatSeconds(clip.duration)) }
        }
        .padding(4)
    }

    private func tag(_ s: String?, icon: String? = nil) -> some View {
        Group {
            if let icon { Image(systemName: icon) } else { Text(s ?? "") }
        }
        .font(.system(size: 9, weight: .semibold))
        .foregroundStyle(.white)
        .padding(.horizontal, 4).padding(.vertical, 1)
        .background(Color.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 3))
    }

    private func handle(leading: Bool) -> some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(Color.white)
            .frame(width: 14, height: height)
            .overlay(Image(systemName: leading ? "chevron.left" : "chevron.right")
                .font(.system(size: 10, weight: .bold)).foregroundStyle(.black))
            .contentShape(Rectangle().inset(by: -8))
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .global)
                    .onChanged { v in m.trimChanged(id: clip.id, leading: leading, dx: v.translation.width) }
                    .onEnded { _ in m.trimEnded() }
            )
    }
}

/// مسطرة الوقت أعلى الخط الزمني
struct RulerView: View {
    let originX: CGFloat
    let pps: CGFloat
    let duration: Double

    var body: some View {
        Canvas { ctx, size in
            let steps: [Double] = [0.5, 1, 2, 5, 10, 15, 30, 60, 120, 300]
            let step = steps.first { CGFloat($0) * pps >= 70 } ?? 600
            let t0 = max(0, floor(Double(-originX / pps) / step) * step)
            let t1 = min(duration + step, Double((size.width - originX) / pps) + step)
            var t = t0
            while t <= t1 {
                let x = originX + CGFloat(t) * pps
                var p = Path()
                p.move(to: CGPoint(x: x, y: size.height - 6))
                p.addLine(to: CGPoint(x: x, y: size.height))
                ctx.stroke(p, with: .color(.white.opacity(0.5)), lineWidth: 1)
                ctx.draw(Text(formatTime(t)).font(.system(size: 9)).foregroundColor(.white.opacity(0.55)),
                         at: CGPoint(x: x, y: size.height - 14))
                let mid = originX + CGFloat(t + step / 2) * pps
                var q = Path()
                q.move(to: CGPoint(x: mid, y: size.height - 3))
                q.addLine(to: CGPoint(x: mid, y: size.height))
                ctx.stroke(q, with: .color(.white.opacity(0.3)), lineWidth: 1)
                t += step
            }
        }
    }
}
