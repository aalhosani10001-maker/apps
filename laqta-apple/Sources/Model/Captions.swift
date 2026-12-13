import Foundation

/// سطر ترجمة بتوقيته على الخط الزمني
struct CaptionLine: Codable, Identifiable, Equatable {
    var id = UUID()
    var start: Double
    var end: Double
    var text: String

    init(start: Double, end: Double, text: String) { self.start = start; self.end = end; self.text = text }

    enum CodingKeys: String, CodingKey { case id, start, end, text }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.v(.id, UUID()); start = c.v(.start, 0); end = c.v(.end, 0); text = c.v(.text, "")
    }
}

/// مقطع كلام خام من محرك التعرف (بلا اعتماد على المكتبة)
struct SpeechSegment: Sendable {
    struct Word: Sendable { var text: String; var start: Double; var end: Double; var prob: Double }
    var text: String
    var start: Double
    var end: Double
    var words: [Word]
    var noSpeechProb: Double
    var avgLogprob: Double
    var compressionRatio: Double
}

/// تحويل الكلام إلى أسطر ترجمة مريحة للقراءة
enum CaptionBuilder {
    /// عبارات يخترعها نموذج الكلام عند الصمت أو الموسيقى
    static let hallucinations = [
        "ترجمة نانسي قنقر", "نانسي قنقر", "اشتركوا في القناة", "اشترك في القناة", "لا تنسوا الاشتراك",
        "شكرا للمشاهدة", "شكراً للمشاهدة", "شكرًا للمشاهدة", "[موسيقى]", "(موسيقى)", "♪",
        "Subtitles by", "Amara.org", "Thank you for watching", "Thanks for watching",
    ]

    static func lines(from segments: [SpeechSegment], maxChars: Int, maxDuration: Double = 4.2) -> [CaptionLine] {
        // 1) كلمات نظيفة من المقاطع الموثوقة فقط
        var words: [SpeechSegment.Word] = []
        for s in segments.sorted(by: { $0.start < $1.start }) {
            if s.noSpeechProb > 0.6 && s.avgLogprob < -0.8 { continue }
            if s.compressionRatio > 2.6 { continue }
            let clean = cleanText(s.text)
            if clean.isEmpty { continue }
            var ws = s.words.map { SpeechSegment.Word(text: cleanText($0.text), start: $0.start, end: $0.end, prob: $0.prob) }
                .filter { !$0.text.isEmpty }
            if ws.isEmpty {
                // لا توقيت للكلمات: نوزّع زمن المقطع على كلماته بالتساوي
                let parts = clean.split(separator: " ").map(String.init)
                let step = max(0.05, (s.end - s.start) / Double(max(1, parts.count)))
                ws = parts.enumerated().map { i, w in .init(text: w, start: s.start + Double(i) * step, end: s.start + Double(i + 1) * step, prob: 1) }
            }
            words += ws
        }
        words = dropLoops(words)
        guard !words.isEmpty else { return [] }

        // 2) تجميع الكلمات في أسطر عند الوقفات وعلامات الترقيم وحد الطول
        var out: [CaptionLine] = []
        var cur: [SpeechSegment.Word] = []
        func flush() {
            guard let f = cur.first, let l = cur.last else { return }
            let text = cur.map(\.text).joined(separator: " ")
            out.append(CaptionLine(start: f.start, end: max(l.end, f.start + 0.3), text: text))
            cur = []
        }
        for w in words {
            if let f = cur.first, let l = cur.last {
                let chars = cur.reduce(0) { $0 + $1.text.count + 1 } + w.text.count
                if chars > maxChars || w.start - l.end > 0.6 || w.end - f.start > maxDuration { flush() }
            }
            cur.append(w)
            let chars = cur.reduce(0) { $0 + $1.text.count + 1 }
            if let ch = w.text.last, ".!?؟،,؛".contains(ch), chars >= maxChars / 2 { flush() }
        }
        flush()

        // 3) دمج الأسطر القصيرة جداً مع ما قبلها إن اتسع
        var merged: [CaptionLine] = []
        for line in out {
            if var prev = merged.last, line.text.count < 12, line.start - prev.end < 0.3,
               prev.text.count + line.text.count + 1 <= Int(Double(maxChars) * 1.25) {
                prev.text += " " + line.text
                prev.end = line.end
                merged[merged.count - 1] = prev
            } else { merged.append(line) }
        }

        // 4) توقيت مريح: حد أدنى للظهور، وبقاء قصير بعد آخر كلمة دون تداخل
        for i in merged.indices {
            let next = i + 1 < merged.count ? merged[i + 1].start - 0.04 : Double.greatestFiniteMagnitude
            let want = max(merged[i].end + 0.25, merged[i].start + 0.9)
            merged[i].end = max(merged[i].start + 0.3, min(want, next))
        }
        return merged
    }

    /// تنظيف نص: أرقام إنجليزية، مسافات، حذف العبارات المخترعة والرموز الخاصة
    static func cleanText(_ s: String) -> String {
        var t = s
        for h in hallucinations { t = t.replacingOccurrences(of: h, with: "", options: .caseInsensitive) }
        if let r = try? NSRegularExpression(pattern: "<\\|[^|]*\\|>") {
            t = r.stringByReplacingMatches(in: t, range: NSRange(t.startIndex..., in: t), withTemplate: "")
        }
        t = westernDigits(t)
        t = t.replacingOccurrences(of: "\u{0640}", with: "")   // التطويل
        t = t.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
        let trimmed = t.trimmingCharacters(in: CharacterSet(charactersIn: " -–—…"))
        return trimmed
    }

    static func westernDigits(_ s: String) -> String {
        var out = ""
        for ch in s.unicodeScalars {
            switch ch.value {
            case 0x0660...0x0669: out.unicodeScalars.append(Unicode.Scalar(ch.value - 0x0660 + 48)!)
            case 0x06F0...0x06F9: out.unicodeScalars.append(Unicode.Scalar(ch.value - 0x06F0 + 48)!)
            default: out.unicodeScalars.append(ch)
            }
        }
        return out
    }

    /// حذف التكرار المرضي (نفس الكلمة أكثر من 3 مرات متتالية)
    static func dropLoops(_ ws: [SpeechSegment.Word]) -> [SpeechSegment.Word] {
        var out: [SpeechSegment.Word] = []
        var run = 0
        for w in ws {
            if let l = out.last, l.text == w.text { run += 1 } else { run = 0 }
            if run < 3 { out.append(w) }
        }
        return out
    }

    // MARK: ملفات الترجمة

    static func srt(_ lines: [CaptionLine]) -> String {
        func ts(_ t: Double) -> String {
            let ms = Int((max(0, t) * 1000).rounded())
            return String(format: "%02d:%02d:%02d,%03d", ms / 3_600_000, ms / 60_000 % 60, ms / 1000 % 60, ms % 1000)
        }
        return lines.enumerated().map { i, l in "\(i + 1)\n\(ts(l.start)) --> \(ts(l.end))\n\(l.text)\n" }.joined(separator: "\n")
    }

    static func plain(_ lines: [CaptionLine]) -> String {
        // نص متصل: سطر جديد عند الوقفات الطويلة فقط
        var out = ""
        var prevEnd = -1.0
        for l in lines {
            if !out.isEmpty { out += (l.start - prevEnd > 1.2) ? "\n\n" : " " }
            out += l.text
            prevEnd = l.end
        }
        return out
    }

    /// يكتب ملفاً مؤقتاً (مع علامة الترميز ليقرأه ويندوز وبرامج المونتاج بالعربي)
    static func writeFile(_ text: String, name: String, ext: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(name).\(ext)")
        try? FileManager.default.removeItem(at: url)
        var data = Data([0xEF, 0xBB, 0xBF])
        data.append(Data(text.utf8))
        try data.write(to: url)
        return url
    }
}

extension Project {
    /// أسطر الترجمة الحالية: من النصوص على الفيديو إن وُجدت (بعد تعديلها)، وإلا من النص المستخرج
    var captionLines: [CaptionLine] {
        let burned = texts.filter { $0.caption }.sorted { $0.start < $1.start }
        if !burned.isEmpty { return burned.map { CaptionLine(start: $0.start, end: $0.end, text: $0.text) } }
        return captions
    }
}
