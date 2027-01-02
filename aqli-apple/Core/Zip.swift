import Foundation
import zlib

/// قارئ أرشيف صغير: لحزم المهارات وملفات وورد
struct Zip {
    private let d: [UInt8]
    private(set) var names: [String] = []
    private var at: [String: (method: Int, size: Int, full: Int, off: Int)] = [:]
    private func u16(_ i: Int) -> Int { i + 1 < d.count ? Int(d[i]) | Int(d[i + 1]) << 8 : 0 }
    private func u32(_ i: Int) -> Int { u16(i) | u16(i + 2) << 16 }

    init?(_ data: Data) {
        d = [UInt8](data)
        guard d.count > 22, d[0] == 0x50, d[1] == 0x4B else { return nil }
        var e = d.count - 22
        while e >= 0, e > d.count - 65600, u32(e) != 0x06054b50 { e -= 1 }
        guard e >= 0, u32(e) == 0x06054b50 else { return nil }
        var p = u32(e + 16)
        for _ in 0..<u16(e + 10) {
            guard p + 46 <= d.count, u32(p) == 0x02014b50 else { break }
            let n = u16(p + 28), end = p + 46 + n
            guard end <= d.count else { break }
            let name = String(decoding: d[(p + 46)..<end], as: UTF8.self)
            names.append(name); at[name] = (u16(p + 10), u32(p + 20), u32(p + 24), u32(p + 42))
            p = end + u16(p + 30) + u16(p + 32)
        }
    }

    func read(_ name: String) -> Data? {
        guard let f = at[name], f.full < 60_000_000, f.off + 30 <= d.count else { return nil }
        let s = f.off + 30 + u16(f.off + 26) + u16(f.off + 28)
        guard s + f.size <= d.count else { return nil }
        if f.method == 0 { return Data(d[s..<(s + f.size)]) }
        guard f.method == 8, f.full > 0 else { return f.full == 0 ? Data() : nil }
        var src = Array(d[s..<(s + f.size)]), out = [UInt8](repeating: 0, count: f.full)
        var z = z_stream()
        guard inflateInit2_(&z, -MAX_WBITS, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK else { return nil }
        defer { inflateEnd(&z) }
        let n = src.count
        let ok = src.withUnsafeMutableBufferPointer { i in out.withUnsafeMutableBufferPointer { o -> Bool in
            z.next_in = i.baseAddress; z.avail_in = uInt(n); z.next_out = o.baseAddress; z.avail_out = uInt(f.full)
            let r = inflate(&z, Z_FINISH); return r == Z_STREAM_END || r == Z_OK
        } }
        return ok ? Data(out.prefix(Int(z.total_out))) : nil
    }

    /// نص ملف وورد
    static func word(_ data: Data) -> String? {
        guard let z = Zip(data), let x = z.read("word/document.xml") else { return nil }
        return String(decoding: x, as: UTF8.self)
            .replacingOccurrences(of: "</w:p>|<w:br[^>]*/>", with: "\n", options: .regularExpression)
            .replacingOccurrences(of: "<w:tab/>|</w:tc>", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression).entities
    }
}

enum SkillFile {
    /// ملف نصي بترويسة (name, description, words) أو بدونها
    static func parse(_ text: String, file: String) -> Skill? {
        var head: [String: String] = [:], body = text.replacingOccurrences(of: "\r\n", with: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        // نُسخت من المحادثة داخل كتلة كود
        if body.hasPrefix("```"), let n = body.firstIndex(of: "\n") { body = String(body[body.index(after: n)...]); if let e = body.range(of: "```", options: .backwards) { body = String(body[..<e.lowerBound]) }; body = body.trimmingCharacters(in: .whitespacesAndNewlines) }
        if body.hasPrefix("---\n"), let e = body.range(of: "\n---", range: body.index(body.startIndex, offsetBy: 3)..<body.endIndex) {
            var key = ""
            for l in body[..<e.lowerBound].split(separator: "\n").dropFirst() {
                if let c = l.firstIndex(of: ":"), !l.hasPrefix(" ") {
                    key = String(l[..<c]).trimmingCharacters(in: .whitespaces).lowercased()
                    head[key] = String(l[l.index(after: c)...]).trimmingCharacters(in: CharacterSet(charactersIn: " \"'>|"))
                } else if !key.isEmpty { head[key] = ((head[key] ?? "") + " " + l.trimmingCharacters(in: .whitespaces)).trimmingCharacters(in: .whitespaces) }
            }
            body = String(body[e.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard body.count > 10 else { return nil }
        let base = (file as NSString).deletingPathExtension
        let title = body.components(separatedBy: "\n").first { $0.hasPrefix("# ") }.map { String($0.dropFirst(2)) }
        let latin = { (s: String) in s.range(of: "^[a-zA-Z0-9_\\- ]+$", options: .regularExpression) != nil }
        var name = head["title"] ?? head["name"] ?? title ?? base
        if latin(name), let t = title, !latin(t) { name = t }
        let id = "user." + Arabic.words(head["name"] ?? name).joined(separator: "-")
        let words = (head["words"] ?? head["triggers"] ?? "").split(whereSeparator: { "،,".contains($0) }).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return Skill(id: id, name: String(name.prefix(60)), about: String((head["description"] ?? "").prefix(600)), words: words, body: body, group: head["group"])
    }

    /// مهارة كتبها العقل داخل رده
    static func inside(_ reply: String) -> Skill? {
        guard let a = reply.range(of: "```"), let b = reply.range(of: "```", range: a.upperBound..<reply.endIndex) else { return nil }
        let t = String(reply[a.lowerBound..<b.upperBound])
        guard t.contains("---"), t.contains("title:"), let s = parse(t, file: "مهارة.md"), !s.words.isEmpty else { return nil }
        return s
    }

    static func load(_ data: Data, file: String) -> [Skill] {
        if let z = Zip(data) {
            return z.names.filter { $0.hasSuffix(".md") && !$0.contains("__MACOSX") && (($0 as NSString).lastPathComponent.uppercased() == "SKILL.MD" || !z.names.contains { $0.uppercased().hasSuffix("SKILL.MD") }) }
                .compactMap { n in z.read(n).flatMap { parse(String(decoding: $0, as: UTF8.self), file: (n as NSString).lastPathComponent.uppercased() == "SKILL.MD" ? file : (n as NSString).lastPathComponent) } }
        }
        return [parse(String(decoding: data, as: UTF8.self), file: file)].compactMap { $0 }
    }
}
