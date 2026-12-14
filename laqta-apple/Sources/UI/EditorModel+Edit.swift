import SwiftUI
import AVFoundation
import ImageIO

/// الحافظة الداخلية للنسخ واللصق بين أجزاء المشروع
@MainActor
enum EditClipboard {
    enum Item { case clip(Clip), text(TextItem), sticker(StickerItem), audio(AudioItem), layer(LayerClip) }
    static var items: [Item] = []
    static var projectID: UUID?
}

/// أدوات التحرير السريعة (مثل برامج المونتاج المعروفة): حذف اليسار واليمين، التقسيم، النسخ واللصق، الطبقات
extension EditorModel {

    var selectedLayer: LayerClip? {
        if case .layer(let id) = sel { return project.layers.first { $0.id == id } }
        return nil
    }

    // MARK: الالتصاق

    /// يلصق الزمن بالمؤشر أو حواف المقاطع أو البداية والنهاية إذا اقترب منها
    func snapped(_ t: Double) -> Double {
        let tol = Double(10 / pps)
        var pts = [currentTime, 0, project.duration]
        pts += project.placements.flatMap { [$0.start, $0.end] }
        if let best = pts.min(by: { abs($0 - t) < abs($1 - t) }), abs(best - t) < tol { return best }
        return t
    }

    // MARK: حذف اليسار / اليمين

    /// يحذف الجزء الذي قبل المؤشر (اليسار) أو بعده (اليمين) من العنصر المحدد، أو من المقطع الذي تحت المؤشر
    func trimToPlayhead(left: Bool) {
        let t = currentTime
        pause()
        switch sel {
        case .text(let id):
            guard let o = project.texts.first(where: { $0.id == id }), t > o.start + 0.05, t < o.end - 0.05 else { return }
            updateText(id) { x in if left { x.duration = o.end - t; x.start = t } else { x.duration = t - o.start } }
        case .sticker(let id):
            guard let o = project.stickers.first(where: { $0.id == id }), t > o.start + 0.05, t < o.end - 0.05 else { return }
            updateSticker(id) { x in if left { x.duration = o.end - t; x.start = t } else { x.duration = t - o.start } }
        case .audio(let id):
            guard let o = project.audios.first(where: { $0.id == id }), t > o.start + 0.05, t < o.end - 0.05 else { return }
            updateAudio(id) { a in
                if left { a.sourceStart = o.sourceStart + (t - o.start); a.start = t } else { a.sourceEnd = o.sourceStart + (t - o.start) }
            }
        case .layer(let id):
            guard let o = project.layers.first(where: { $0.id == id }), t > o.start + 0.05, t < o.end - 0.05 else { return }
            updateLayer(id) { l in
                if left {
                    if o.isPhoto { l.srcEnd = o.srcEnd - (t - o.start) } else { l.srcStart = o.srcStart + (t - o.start) }
                    l.start = t
                } else { l.srcEnd = o.srcStart + (t - o.start) }
            }
        default:
            guard let loc = project.locate(t) else { return }
            let i = loc.index
            var c = project.clips[i]
            guard loc.local > 0.05, loc.local < c.duration - 0.05 else { return }
            let cut = c.start + loc.local * c.speed
            if left { c.start = cut } else { c.end = cut }
            mutate { $0.clips[i] = c }
            sel = .clip(c.id)
            if left, i < project.placements.count {
                currentTime = project.placements[i].start
                seekNow(currentTime)
            }
        }
    }

    // MARK: التقسيم الشامل

    /// يقسم العنصر المحدد عند المؤشر، وإن لم يكن هناك تحديد يقسم المقطع الذي تحت المؤشر
    func splitAtPlayhead() {
        let t = currentTime
        pause()
        switch sel {
        case .audio: splitSelectedAudio()
        case .text(let id):
            guard let o = project.texts.first(where: { $0.id == id }), t > o.start + 0.1, t < o.end - 0.1 else { return }
            var a = o, b = o
            a.duration = t - o.start
            b.id = UUID(); b.start = t; b.duration = o.end - t
            mutate { p in if let i = p.texts.firstIndex(where: { $0.id == id }) { p.texts[i] = a; p.texts.insert(b, at: i + 1) } }
            sel = .text(b.id)
        case .sticker(let id):
            guard let o = project.stickers.first(where: { $0.id == id }), t > o.start + 0.1, t < o.end - 0.1 else { return }
            var a = o, b = o
            a.duration = t - o.start
            b.id = UUID(); b.start = t; b.duration = o.end - t
            mutate { p in if let i = p.stickers.firstIndex(where: { $0.id == id }) { p.stickers[i] = a; p.stickers.insert(b, at: i + 1) } }
            sel = .sticker(b.id)
        case .layer(let id):
            guard let o = project.layers.first(where: { $0.id == id }), t > o.start + 0.1, t < o.end - 0.1 else { return }
            var a = o, b = o
            a.srcEnd = o.srcStart + (t - o.start)
            b.id = UUID(); b.start = t
            if o.isPhoto { b.srcStart = 0; b.srcEnd = o.end - t } else { b.srcStart = a.srcEnd }
            mutate { p in if let i = p.layers.firstIndex(where: { $0.id == id }) { p.layers[i] = a; p.layers.insert(b, at: i + 1) } }
            sel = .layer(b.id)
        default:
            split()
        }
    }

    // MARK: الحذف الشامل

    func deleteSelection() {
        if !multi.isEmpty { deleteMulti(); return }
        switch sel {
        case .clip: deleteSelected()
        case .text: deleteSelectedText()
        case .sticker: deleteSelectedSticker()
        case .audio: deleteSelectedAudio()
        case .layer: deleteSelectedLayer()
        case .none: break
        }
    }

    // MARK: النسخ واللصق

    var canPaste: Bool { !EditClipboard.items.isEmpty && EditClipboard.projectID == project.id }

    private func clipboardItem(_ s: Selection) -> EditClipboard.Item? {
        switch s {
        case .clip(let id): return project.clips.first { $0.id == id }.map { .clip($0) }
        case .text(let id): return project.texts.first { $0.id == id }.map { .text($0) }
        case .sticker(let id): return project.stickers.first { $0.id == id }.map { .sticker($0) }
        case .audio(let id): return project.audios.first { $0.id == id }.map { .audio($0) }
        case .layer(let id): return project.layers.first { $0.id == id }.map { .layer($0) }
        }
    }

    /// ينسخ العنصر المحدد أو كل العناصر المحددة معاً
    func copySelection() {
        var sels: [Selection] = Array(multi)
        if sels.isEmpty, let s = sel { sels = [s] }
        // المقاطع بترتيبها في الفيديو
        let order = Dictionary(uniqueKeysWithValues: project.clips.enumerated().map { ($0.element.id, $0.offset) })
        sels.sort { a, b in
            if case .clip(let x) = a, case .clip(let y) = b { return (order[x] ?? 0) < (order[y] ?? 0) }
            return false
        }
        let items = sels.compactMap { clipboardItem($0) }
        guard !items.isEmpty else { return }
        EditClipboard.items = items
        EditClipboard.projectID = project.id
        objectWillChange.send()
    }

    /// يلصق عند المؤشر: المقاطع بعد المقطع الذي تحت المؤشر، والعناصر الأخرى بنفس المسافات بينها
    func paste() {
        guard canPaste else { return }
        let t = currentTime
        let items = EditClipboard.items
        let base = items.compactMap { item -> Double? in
            switch item {
            case .clip: return nil
            case .text(let x): return x.start
            case .sticker(let x): return x.start
            case .audio(let x): return x.start
            case .layer(let x): return x.start
            }
        }.min() ?? 0
        var newSel: [Selection] = []
        mutate { p in
            var at = p.locate(t).map { $0.index + 1 } ?? p.clips.count
            for item in items {
                switch item {
                case .clip(let c):
                    let copy = c.copyWithNewID()
                    p.clips.insert(copy, at: min(at, p.clips.count)); at += 1
                    newSel.append(.clip(copy.id))
                case .text(var x):
                    x.id = UUID(); x.start = t + x.start - base; x.caption = false
                    p.texts.append(x); newSel.append(.text(x.id))
                case .sticker(var x):
                    x.id = UUID(); x.start = t + x.start - base
                    p.stickers.append(x); newSel.append(.sticker(x.id))
                case .audio(var x):
                    x.id = UUID(); x.start = t + x.start - base
                    p.audios.append(x); newSel.append(.audio(x.id))
                case .layer(var x):
                    x.id = UUID(); x.start = t + x.start - base
                    p.layers.append(x); newSel.append(.layer(x.id))
                }
            }
        }
        if newSel.count == 1 { multi = []; sel = newSel[0] } else { sel = nil; multi = Set(newSel) }
    }

    // MARK: التحديد المتعدد

    /// يضيف العنصر إلى التحديد أو يزيله منه
    func toggleInMulti(_ s: Selection) {
        if multi.isEmpty, let cur = sel, cur != s { multi.insert(cur) }
        if multi.contains(s) { multi.remove(s) } else { multi.insert(s) }
        normalizeMulti()
    }

    func setMulti(_ items: [Selection], adding: Bool) {
        var set = adding ? multi : []
        if adding, let cur = sel { set.insert(cur) }
        set.formUnion(items)
        multi = set
        normalizeMulti()
    }

    /// عنصر واحد = تحديد عادي، أكثر = تحديد متعدد
    private func normalizeMulti() {
        if multi.count == 1, let only = multi.first { multi = []; sel = only }
        else if multi.count > 1 { sel = nil }
        else { sel = nil }
    }

    func selectAll() {
        var all: [Selection] = project.clips.map { .clip($0.id) }
        all += project.layers.map { .layer($0.id) }
        all += project.texts.map { .text($0.id) }
        all += project.stickers.map { .sticker($0.id) }
        all += project.audios.map { .audio($0.id) }
        multi = Set(all)
        normalizeMulti()
    }

    func clearSelection() { multi = []; sel = nil; multiMode = false }

    func deleteMulti() {
        let s = multi
        guard !s.isEmpty else { return }
        mutate { p in
            p.clips.removeAll { s.contains(.clip($0.id)) }
            p.texts.removeAll { s.contains(.text($0.id)) }
            p.stickers.removeAll { s.contains(.sticker($0.id)) }
            p.audios.removeAll { s.contains(.audio($0.id)) }
            p.layers.removeAll { s.contains(.layer($0.id)) }
        }
        multi = []
        sel = nil
        currentTime = min(currentTime, project.duration)
        seekNow(currentTime)
    }

    /// تكرار العنصر المحدد مباشرة بعده
    func duplicateSelection() {
        switch sel {
        case .clip: duplicateSelected()
        case .text: duplicateSelectedText()
        case .layer(let id):
            guard let o = project.layers.first(where: { $0.id == id }) else { return }
            var b = o; b.id = UUID(); b.start = o.end
            mutate { $0.layers.append(b) }
            sel = .layer(b.id)
        case .sticker(let id):
            guard let o = project.stickers.first(where: { $0.id == id }) else { return }
            var b = o; b.id = UUID(); b.start = o.end
            mutate { $0.stickers.append(b) }
            sel = .sticker(b.id)
        case .audio(let id):
            guard let o = project.audios.first(where: { $0.id == id }) else { return }
            var b = o; b.id = UUID(); b.start = o.end
            mutate { $0.audios.append(b) }
            sel = .audio(b.id)
        case .none: break
        }
    }

    // MARK: فصل الصوت

    /// يفصل صوت المقطع إلى صف الصوت حتى تحركه أو تقصه وحده
    func extractClipAudio() {
        guard let i = selectedIndex, i < project.placements.count else { return }
        let c = project.clips[i]
        guard !c.isPhoto, abs(c.speed - 1) < 0.01, c.volume > 0 else {
            errorText = c.isPhoto ? "الصورة ليس فيها صوت" : (c.volume == 0 ? "صوت المقطع مكتوم" : "أرجع سرعة المقطع إلى 1× أولاً")
            return
        }
        var a = AudioItem(fileName: c.audioFile ?? c.fileName, name: "تعليق - صوت المقطع", sourceDuration: c.sourceDuration)
        a.start = project.placements[i].start
        a.sourceStart = c.start
        a.sourceEnd = c.end
        a.volume = c.volume
        mutate { p in
            p.clips[i].volume = 0
            p.audios.append(a)
        }
        sel = .audio(a.id)
    }

    // MARK: الطبقات

    func addLayers(_ clips: [Clip]) {
        guard !clips.isEmpty else { return }
        var t = currentTime
        var added: [LayerClip] = []
        for c in clips {
            var l = LayerClip(fileName: c.fileName, isPhoto: c.isPhoto, sourceDuration: c.sourceDuration, start: t)
            l.srcStart = c.isPhoto ? 0 : c.start
            l.srcEnd = c.isPhoto ? min(c.sourceDuration, 5) : c.end
            added.append(l)
            t = l.end
        }
        mutate { $0.layers += added }
        if let last = added.last { sel = Selection.layer(last.id) }
    }

    func updateLayer(_ id: UUID, _ f: (inout LayerClip) -> Void) {
        guard let i = project.layers.firstIndex(where: { $0.id == id }) else { return }
        var l = project.layers[i]
        f(&l)
        guard l != project.layers[i] else { return }
        mutate { $0.layers[i] = l }
    }

    func deleteSelectedLayer() {
        guard case .layer(let id) = sel else { return }
        mutate { $0.layers.removeAll { $0.id == id } }
        sel = nil
    }

    /// يحوّل الطبقة إلى مقطع رئيسي في مكانها، أو العكس
    func layerToMain() {
        guard let l = selectedLayer else { return }
        var c = Clip(fileName: l.fileName, sourceDuration: l.sourceDuration, isPhoto: l.isPhoto)
        c.start = l.srcStart
        c.end = l.srcEnd
        let at = project.locate(l.start).map { $0.index + 1 } ?? project.clips.count
        mutate { p in
            p.layers.removeAll { $0.id == l.id }
            p.clips.insert(c, at: min(at, p.clips.count))
        }
        sel = .clip(c.id)
    }

    // MARK: إعادة ترتيب المقاطع بالسحب

    func moveClip(_ id: UUID, to target: Int) {
        guard let i = project.clips.firstIndex(where: { $0.id == id }) else { return }
        var clips = project.clips
        let c = clips.remove(at: i)
        let t = min(max(0, target), clips.count)
        guard t != i else { return }
        clips.insert(c, at: t)
        mutate { $0.clips = clips }
        sel = .clip(id)
        if t < project.placements.count { currentTime = project.placements[t].start; seekNow(currentTime) }
    }

    // MARK: تجميد الإطار

    /// يقسم المقطع عند المؤشر ويضع صورة ثابتة من نفس اللحظة لمدة 3 ثوانٍ
    func freezeFrame() {
        guard let loc = project.locate(currentTime) else { return }
        let i = loc.index
        let c = project.clips[i]
        guard !c.isPhoto else { errorText = "المقطع صورة ثابتة أصلاً"; return }
        let src = c.start + loc.local * c.speed
        pause()
        busy = true
        let url = mediaURL(c.fileName)
        let pid = project.id
        Task {
            defer { busy = false }
            do {
                let gen = AVAssetImageGenerator(asset: AVURLAsset(url: url))
                gen.appliesPreferredTrackTransform = true
                gen.requestedTimeToleranceBefore = .zero
                gen.requestedTimeToleranceAfter = .zero
                let img = try await gen.image(at: CMTime(seconds: src, preferredTimescale: 600)).image
                let png = FileManager.default.temporaryDirectory.appendingPathComponent("freeze-\(UUID().uuidString).png")
                guard let dest = CGImageDestinationCreateWithURL(png as CFURL, "public.png" as CFString, 1, nil) else { return }
                CGImageDestinationAddImage(dest, img, nil)
                CGImageDestinationFinalize(dest)
                var f = try await store.addPhoto(projectID: pid, from: png)
                try? FileManager.default.removeItem(at: png)
                f.end = min(3, f.sourceDuration)
                f.color = c.color; f.fill = c.fill; f.zoom = c.zoom; f.offsetX = c.offsetX; f.offsetY = c.offsetY
                f.flip = c.flip; f.rotation = c.rotation
                guard let j = project.clips.firstIndex(where: { $0.id == c.id }) else { return }
                let cur = project.clips[j]
                if src > cur.start + 0.1, src < cur.end - 0.1 {
                    var a = cur, b = cur.copyWithNewID()
                    a.end = src; b.start = src
                    mutate { p in p.clips[j] = a; p.clips.insert(f, at: j + 1); p.clips.insert(b, at: j + 2) }
                } else {
                    let at = src <= cur.start + 0.1 ? j : j + 1
                    mutate { $0.clips.insert(f, at: at) }
                }
                sel = .clip(f.id)
            } catch {
                errorText = "تعذّر تجميد الإطار"
                Diag.shared.log("تجميد الإطار: \(error)")
            }
        }
    }

    // MARK: القفز بين القصّات

    /// ينتقل إلى القصّة التالية أو السابقة (حواف المقاطع والعناصر)
    func jumpToCut(next: Bool) {
        var pts = project.placements.flatMap { [$0.start, $0.end] }
        pts += project.texts.flatMap { [$0.start, $0.end] } + project.audios.flatMap { [$0.start, $0.end] }
        pts += project.layers.flatMap { [$0.start, $0.end] } + project.stickers.flatMap { [$0.start, $0.end] }
        pts = pts.filter { $0 >= 0 && $0 <= project.duration }
        let t = currentTime
        let target = next ? pts.filter { $0 > t + 0.02 }.min() : pts.filter { $0 < t - 0.02 }.max()
        if let target { pause(); scrub(to: target) }
    }

    // MARK: التنقل الدقيق

    func step(_ seconds: Double) {
        pause()
        scrub(to: min(max(0, currentTime + seconds), project.duration))
    }

    func zoomTimeline(_ factor: CGFloat) { pps = min(600, max(8, pps * factor)) }
}
