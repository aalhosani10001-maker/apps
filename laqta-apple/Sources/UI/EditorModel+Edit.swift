import SwiftUI

/// الحافظة الداخلية للنسخ واللصق بين أجزاء المشروع
@MainActor
enum EditClipboard {
    enum Item { case clip(Clip), text(TextItem), sticker(StickerItem), audio(AudioItem), layer(LayerClip) }
    static var item: Item?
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

    var canPaste: Bool { EditClipboard.item != nil && EditClipboard.projectID == project.id }

    func copySelection() {
        switch sel {
        case .clip: if let c = selectedClip { EditClipboard.item = .clip(c) }
        case .text: if let t = selectedText { EditClipboard.item = .text(t) }
        case .sticker: if let s = selectedSticker { EditClipboard.item = .sticker(s) }
        case .audio: if let a = selectedAudio { EditClipboard.item = .audio(a) }
        case .layer: if let l = selectedLayer { EditClipboard.item = .layer(l) }
        case .none: return
        }
        EditClipboard.projectID = project.id
        objectWillChange.send()
    }

    /// يلصق عند المؤشر (والمقطع بعد المقطع الذي تحت المؤشر)
    func paste() {
        guard canPaste, let item = EditClipboard.item else { return }
        let t = currentTime
        switch item {
        case .clip(let c):
            let copy = c.copyWithNewID()
            let at = project.locate(t).map { $0.index + 1 } ?? project.clips.count
            mutate { $0.clips.insert(copy, at: min(at, $0.clips.count)) }
            sel = .clip(copy.id)
        case .text(var x):
            x.id = UUID(); x.start = t; x.caption = false
            mutate { $0.texts.append(x) }
            sel = .text(x.id)
        case .sticker(var x):
            x.id = UUID(); x.start = t
            mutate { $0.stickers.append(x) }
            sel = .sticker(x.id)
        case .audio(var x):
            x.id = UUID(); x.start = t
            mutate { $0.audios.append(x) }
            sel = .audio(x.id)
        case .layer(var x):
            x.id = UUID(); x.start = t
            mutate { $0.layers.append(x) }
            sel = .layer(x.id)
        }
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

    // MARK: التنقل الدقيق

    func step(_ seconds: Double) {
        pause()
        scrub(to: min(max(0, currentTime + seconds), project.duration))
    }

    func zoomTimeline(_ factor: CGFloat) { pps = min(600, max(8, pps * factor)) }
}
