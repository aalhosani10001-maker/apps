import SwiftUI

/// النصوص والموسيقى والانتقالات والألوان
extension EditorModel {

    var selectedText: TextItem? {
        if case .text(let id) = sel { return project.texts.first { $0.id == id } }
        return nil
    }
    var selectedAudio: AudioItem? {
        if case .audio(let id) = sel { return project.audios.first { $0.id == id } }
        return nil
    }

    // MARK: النصوص

    func addText() {
        var t = TextItem()
        t.start = min(currentTime, max(0, project.duration - 0.5))
        t.duration = max(0.5, min(3, project.duration - t.start))
        mutate { $0.texts.append(t) }
        sel = .text(t.id)
    }

    func updateText(_ id: UUID, rebuild: Bool = true, _ f: (inout TextItem) -> Void) {
        guard let i = project.texts.firstIndex(where: { $0.id == id }) else { return }
        var t = project.texts[i]
        f(&t)
        guard t != project.texts[i] else { return }
        if rebuild { mutate { $0.texts[i] = t } } else { project.texts[i] = t }
    }

    func deleteSelectedText() {
        guard case .text(let id) = sel else { return }
        mutate { $0.texts.removeAll { $0.id == id } }
        sel = nil
    }

    func duplicateSelectedText() {
        guard var t = selectedText else { return }
        t.id = UUID()
        t.start = min(t.end, max(0, project.duration - t.duration))
        mutate { $0.texts.append(t) }
        sel = .text(t.id)
    }

    /// سحب النص أو الملصق فوق المعاينة (يُرسم عند الإفلات)
    func beginOverlayDrag() {
        guard itemOrigin == nil else { return }
        undoStack.append(project)
        redoStack.removeAll()
        itemOrigin = (selectedText, nil, selectedSticker, selectedLayer)
    }

    func overlayDragged(to p: CGPoint) {
        let x = min(0.98, max(0.02, p.x)), y = min(0.98, max(0.02, p.y))
        switch sel {
        case .text(let id): updateText(id, rebuild: false) { $0.x = x; $0.y = y }
        case .sticker(let id):
            if let i = project.stickers.firstIndex(where: { $0.id == id }) { project.stickers[i].x = x; project.stickers[i].y = y }
        case .layer(let id):
            if let i = project.layers.firstIndex(where: { $0.id == id }) { project.layers[i].x = p.x; project.layers[i].y = p.y }
        default: break
        }
    }

    // MARK: الملصقات

    var selectedSticker: StickerItem? {
        if case .sticker(let id) = sel { return project.stickers.first { $0.id == id } }
        return nil
    }

    func addSticker(_ s: StickerItem) {
        var s = s
        s.start = 0
        s.duration = max(0.5, project.duration)
        mutate { $0.stickers.append(s) }
        sel = .sticker(s.id)
    }

    func updateSticker(_ id: UUID, _ f: (inout StickerItem) -> Void) {
        guard let i = project.stickers.firstIndex(where: { $0.id == id }) else { return }
        var s = project.stickers[i]
        f(&s)
        guard s != project.stickers[i] else { return }
        mutate { $0.stickers[i] = s }
    }

    func deleteSelectedSticker() {
        guard case .sticker(let id) = sel else { return }
        mutate { $0.stickers.removeAll { $0.id == id } }
        sel = nil
    }

    // MARK: التعليق الصوتي

    func addVoice(_ a: AudioItem, at start: Double) {
        var a = a
        a.start = max(0, start)
        mutate { $0.audios.append(a) }
        sel = .audio(a.id)
    }

    // MARK: الموسيقى

    func addAudios(_ items: [AudioItem]) {
        guard !items.isEmpty else { return }
        var list = items
        for i in list.indices {
            list[i].start = project.audios.isEmpty && i == 0 ? 0 : min(currentTime, max(0, project.duration - 1))
        }
        mutate { $0.audios.append(contentsOf: list) }
        sel = .audio(list[0].id)
    }

    func updateAudio(_ id: UUID, _ f: (inout AudioItem) -> Void) {
        guard let i = project.audios.firstIndex(where: { $0.id == id }) else { return }
        var a = project.audios[i]
        f(&a)
        guard a != project.audios[i] else { return }
        mutate { $0.audios[i] = a }
    }

    func deleteSelectedAudio() {
        guard case .audio(let id) = sel else { return }
        mutate { $0.audios.removeAll { $0.id == id } }
        sel = nil
    }

    /// تقسيم الموسيقى عند المؤشر
    func splitSelectedAudio() {
        guard let a = selectedAudio, currentTime > a.start + 0.2, currentTime < a.end - 0.2 else { return }
        let cut = a.sourceStart + (currentTime - a.start)
        var first = a, second = a
        first.sourceEnd = cut
        second.id = UUID()
        second.sourceStart = cut
        second.start = currentTime
        mutate { p in
            if let i = p.audios.firstIndex(where: { $0.id == a.id }) {
                p.audios[i] = first
                p.audios.insert(second, at: i + 1)
            }
        }
        sel = .audio(second.id)
    }

    // MARK: سحب عناصر النص والموسيقى على الخط الزمني

    enum ItemEdge { case move, leading, trailing }

    func itemDragChanged(_ s: Selection, edge: ItemEdge, dx: CGFloat) {
        if itemOrigin == nil {
            undoStack.append(project)
            redoStack.removeAll()
            pause()
            switch s {
            case .text(let id): itemOrigin = (project.texts.first { $0.id == id }, nil, nil, nil)
            case .audio(let id): itemOrigin = (nil, project.audios.first { $0.id == id }, nil, nil)
            case .sticker(let id): itemOrigin = (nil, nil, project.stickers.first { $0.id == id }, nil)
            case .layer(let id): itemOrigin = (nil, nil, nil, project.layers.first { $0.id == id })
            case .clip: return
            }
        }
        var d = Double(dx / pps)
        let total = project.duration
        // التصاق بالمؤشر وحواف المقاطع (مثل المغناطيس)
        if let o = itemOrigin {
            let anchor: Double? = {
                switch edge {
                case .move, .leading: return o.text?.start ?? o.audio?.start ?? o.sticker?.start ?? o.layer?.start
                case .trailing: return o.text?.end ?? o.audio?.end ?? o.sticker?.end ?? o.layer?.end
                }
            }()
            if let a = anchor { d = snapped(a + d) - a }
        }
        if let o = itemOrigin?.text, let i = project.texts.firstIndex(where: { $0.id == o.id }) {
            var t = o
            switch edge {
            case .move: t.start = min(max(0, o.start + d), max(0, total - o.duration))
            case .leading:
                let s = min(max(0, o.start + d), o.end - 0.3)
                t.start = s; t.duration = o.end - s
            case .trailing: t.duration = max(0.3, min(o.duration + d, total - o.start))
            }
            project.texts[i] = t
        } else if let o = itemOrigin?.sticker, let i = project.stickers.firstIndex(where: { $0.id == o.id }) {
            var t = o
            switch edge {
            case .move: t.start = min(max(0, o.start + d), max(0, total - o.duration))
            case .leading:
                let s = min(max(0, o.start + d), o.end - 0.3)
                t.start = s; t.duration = o.end - s
            case .trailing: t.duration = max(0.3, min(o.duration + d, total - o.start))
            }
            project.stickers[i] = t
        } else if let o = itemOrigin?.audio, let i = project.audios.firstIndex(where: { $0.id == o.id }) {
            var a = o
            switch edge {
            case .move: a.start = min(max(0, o.start + d), max(0, total - 0.3))
            case .leading:
                // البداية تتحرك ومعها نقطة البدء داخل الملف
                let dd = min(max(-o.sourceStart, d), o.duration - 0.3)
                a.start = max(0, o.start + dd); a.sourceStart = o.sourceStart + dd
            case .trailing: a.sourceEnd = max(o.sourceStart + 0.3, min(o.sourceDuration, o.sourceEnd + d))
            }
            project.audios[i] = a
        } else if let o = itemOrigin?.layer, let i = project.layers.firstIndex(where: { $0.id == o.id }) {
            var l = o
            switch edge {
            case .move: l.start = min(max(0, o.start + d), max(0, total - 0.3))
            case .leading:
                let lo = o.isPhoto ? -o.start : -o.srcStart
                let dd = min(max(lo, d), o.duration - 0.2)
                l.start = max(0, o.start + dd)
                if o.isPhoto { l.srcEnd = o.srcEnd - dd } else { l.srcStart = o.srcStart + dd }
            case .trailing: l.srcEnd = max(l.srcStart + 0.2, min(o.sourceDuration, o.srcEnd + d))
            }
            project.layers[i] = l
        }
    }

    func itemDragEnded() {
        guard itemOrigin != nil else { return }
        itemOrigin = nil
        saveNow()
        rebuild()
    }

    // MARK: الانتقالات والألوان

    func setTransition(at index: Int, _ t: Transition) {
        guard index < project.clips.count - 1, project.clips[index].transition != t else { return }
        mutate { $0.clips[index].transition = t }
    }

    func applyTransitionToAll(_ t: Transition) {
        mutate { p in for i in p.clips.indices.dropLast() { p.clips[i].transition = t } }
    }

    func setBackground(_ k: BackgroundKind, _ hex: String?) {
        guard k != project.background || (hex != nil && hex != project.backgroundHex) else { return }
        mutate { $0.background = k; if let hex { $0.backgroundHex = hex } }
    }

    func applyColorToAll(_ c: ColorAdjust) {
        mutate { p in for i in p.clips.indices { p.clips[i].color = c } }
    }
}
