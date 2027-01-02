import Foundation
import zlib

/// كاتب أرشيف بسيط بلا ضغط، يكفي لملفات المكتب
struct ZipWriter {
    private var body = Data(), dir = Data(), n = 0
    mutating func add(_ name: String, _ text: String) { add(name, Data(text.utf8)) }
    mutating func add(_ name: String, _ d: Data) {
        let crc = UInt32(d.withUnsafeBytes { crc32(0, $0.bindMemory(to: UInt8.self).baseAddress, uInt(d.count)) }), nm = Data(name.utf8), at = body.count
        func u16(_ v: Int) -> Data { Data([UInt8(v & 255), UInt8(v >> 8 & 255)]) }
        func u32(_ v: Int) -> Data { u16(v & 0xFFFF) + u16(v >> 16 & 0xFFFF) }
        // الإصدار، أعلام يونيكود، بلا ضغط، تاريخ ثابت، البصمة، الحجمان، الأطوال
        func join(_ l: [Data]) -> Data { var o = Data(); for x in l { o.append(x) }; return o }
        let size = u32(d.count), zero = u16(0)
        let meta = join([u16(20), u16(0x0800), zero, zero, u16(0x5C21), u32(Int(crc)), size, size, u16(nm.count), zero])
        for x in [u32(0x04034b50), meta, nm, d] { body.append(x) }
        for x in [u32(0x02014b50), u16(20), meta, zero, zero, zero, u32(0), u32(at), nm] { dir.append(x) }
        n += 1
    }
    var data: Data {
        func u16(_ v: Int) -> Data { Data([UInt8(v & 255), UInt8(v >> 8 & 255)]) }
        func u32(_ v: Int) -> Data { u16(v & 0xFFFF) + u16(v >> 16 & 0xFFFF) }
        var o = body; let zero = u16(0)
        for x in [dir, u32(0x06054b50), zero, zero, u16(n), u16(n), u32(dir.count), u32(body.count), zero] { o.append(x) }
        return o
    }
}

/// نص منسق بعلامات بسيطة يتحول إلى شاشة أو وورد أو عرض
enum Block: Equatable {
    case head(Int, String), para(String), bullet(String), number(Int, String), quote(String), code(String), table([[String]])
    static func parse(_ text: String) -> [Block] {
        var o: [Block] = [], code: [String]?, rows: [[String]] = []
        func flush() { if !rows.isEmpty { o.append(.table(rows)); rows = [] } }
        for l in text.components(separatedBy: "\n") {
            let t = l.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("```") { flush(); if let c = code { o.append(.code(c.joined(separator: "\n"))); code = nil } else { code = [] }; continue }
            if code != nil { code!.append(l); continue }
            if t.hasPrefix("|"), t.count > 2 {
                let c = t.trimmingCharacters(in: CharacterSet(charactersIn: "|")).components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
                if !c.allSatisfy({ $0.range(of: "^:?-{2,}:?$", options: .regularExpression) != nil }) { rows.append(c) }
                continue
            }
            flush()
            if t.isEmpty || t == "---" || t == "***" { continue }
            if t.hasPrefix("#") { let n = t.prefix { $0 == "#" }.count; o.append(.head(min(3, n), t.trimmingCharacters(in: CharacterSet(charactersIn: "# *")))) }
            else if t.hasPrefix("**"), t.hasSuffix("**") || t.hasSuffix("**:"), t.count < 90, t.components(separatedBy: "**").count == 3 { o.append(.head(3, t.replacingOccurrences(of: "**", with: ""))) }
            else if t.hasPrefix("> ") { o.append(.quote(String(t.dropFirst(2)))) }
            else if let p = ["- ", "* ", "• "].first(where: t.hasPrefix) { o.append(.bullet(String(t.dropFirst(p.count)).trimmingCharacters(in: .whitespaces))) }
            else if let m = t.range(of: "^\\d{1,2}[.)-]\\s+", options: .regularExpression) { o.append(.number(Int(t.prefix { $0.isNumber }) ?? 1, String(t[m.upperBound...]))) }
            else { o.append(.para(t)) }
        }
        if let c = code { o.append(.code(c.joined(separator: "\n"))) }
        flush(); return o
    }
}

enum Office {
    static func esc(_ s: String) -> String {
        String(String.UnicodeScalarView(s.unicodeScalars.filter { $0.value >= 32 || $0 == "\t" })).replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }
    static func rtl(_ s: String) -> Bool {
        for u in s.unicodeScalars { if (0x0590...0x08FF).contains(u.value) { return true }; if u.properties.isAlphabetic { return false } }
        return true
    }
    /// يقسم النص إلى (نص، عريض)
    static func runs(_ s: String) -> [(String, Bool)] {
        s.replacingOccurrences(of: "`", with: "").components(separatedBy: "**").enumerated().filter { !$0.element.isEmpty }.map { ($0.element.replacingOccurrences(of: "(^|\\s)\\*(\\S[^*]*)\\*", with: "$1$2", options: .regularExpression), $0.offset % 2 == 1) }
    }
    static func plain(_ s: String) -> String { runs(s).map(\.0).joined() }
    /// عنوان الملف: أول عنوان في النص
    static func title(_ b: [Block], _ other: String) -> String { for x in b { if case .head(_, let t) = x { return plain(t) } }; return other }

    private static let xml = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"
    private static let office = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
    private static let pack = "http://schemas.openxmlformats.org/package/2006"

    // MARK: وورد
    static func word(_ text: String) -> Data {
        let b = Block.parse(text)
        func run(_ s: String, _ bold: Bool, _ r: Bool, _ extra: String = "") -> String { "<w:r><w:rPr>" + extra + (bold ? "<w:b/><w:bCs/>" : "") + (r ? "<w:rtl/>" : "") + "</w:rPr><w:t xml:space=\"preserve\">\(esc(s))</w:t></w:r>" }
        func p(_ s: String, _ style: String = "", _ props: String = "", bold: Bool = false) -> String {
            let r = rtl(s)
            return "<w:p><w:pPr>" + (style.isEmpty ? "" : "<w:pStyle w:val=\"\(style)\"/>") + props + (r ? "<w:bidi/>" : "") + "</w:pPr>" + runs(s).map { run($0.0, $0.1 || bold, r) }.joined() + "</w:p>"
        }
        var body = "", lists = 1, inList = false
        for (i, x) in b.enumerated() {
            if case .number = x { if !inList { lists += 1; inList = true } } else if case .bullet = x {} else { inList = false }
            switch x {
            case .head(let n, let t): body += p(t, i == 0 && n == 1 ? "Title" : "Heading\(n)")
            case .para(let t): body += p(t)
            case .quote(let t): body += p(t, "Quote")
            case .bullet(let t): body += p(t, "ListParagraph", "<w:numPr><w:ilvl w:val=\"0\"/><w:numId w:val=\"1\"/></w:numPr>")
            case .number(_, let t): body += p(t, "ListParagraph", "<w:numPr><w:ilvl w:val=\"0\"/><w:numId w:val=\"\(lists)\"/></w:numPr>")
            case .code(let t): body += t.components(separatedBy: "\n").map { "<w:p><w:pPr><w:pStyle w:val=\"Code\"/></w:pPr><w:r><w:t xml:space=\"preserve\">\(esc($0))</w:t></w:r></w:p>" }.joined()
            case .table(let rows):
                let n = rows.map(\.count).max() ?? 1, w = 9020 / n
                body += "<w:tbl><w:tblPr><w:tblStyle w:val=\"TableGrid\"/>" + (rtl(rows.first?.first ?? "") ? "<w:bidiVisual/>" : "") + "<w:tblW w:w=\"5000\" w:type=\"pct\"/></w:tblPr><w:tblGrid>" + String(repeating: "<w:gridCol w:w=\"\(w)\"/>", count: n) + "</w:tblGrid>"
                for (k, r) in rows.enumerated() {
                    let shade = k == 0 ? "<w:shd w:val=\"clear\" w:color=\"auto\" w:fill=\"E6ECEF\"/>" : ""
                    body += "<w:tr>"; if k == 0 { body += "<w:trPr><w:tblHeader/></w:trPr>" }
                    for c in 0..<n {
                        let cell: String = p(c < r.count ? r[c] : "", "TableText", "", bold: k == 0)
                        body += "<w:tc><w:tcPr><w:tcW w:w=\"\(w)\" w:type=\"dxa\"/>\(shade)</w:tcPr>\(cell)</w:tc>"
                    }
                    body += "</w:tr>"
                }
                body += "</w:tbl><w:p/>"
            }
        }
        let ns = "xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\" xmlns:r=\"\(office)\""
        func style(_ id: String, _ name: String, _ size: Int, _ ppr: String, _ rpr: String = "", base: String = "Normal") -> String {
            "<w:style w:type=\"paragraph\" w:styleId=\"\(id)\"><w:name w:val=\"\(name)\"/><w:basedOn w:val=\"\(base)\"/><w:qFormat/><w:pPr>\(ppr)</w:pPr><w:rPr>\(rpr)<w:sz w:val=\"\(size)\"/><w:szCs w:val=\"\(size)\"/></w:rPr></w:style>"
        }
        let h = { (n: Int) in "<w:keepNext/><w:spacing w:before=\"\(n == 1 ? 360 : 260)\" w:after=\"100\"/><w:outlineLvl w:val=\"\(n - 1)\"/>" }, bold = "<w:b/><w:bCs/><w:color w:val=\"1F3540\"/>"
        let styles = xml + "<w:styles \(ns)><w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:ascii=\"Calibri\" w:hAnsi=\"Calibri\" w:eastAsia=\"Calibri\" w:cs=\"Arial\"/><w:sz w:val=\"24\"/><w:szCs w:val=\"24\"/><w:lang w:val=\"en-US\" w:bidi=\"ar-AE\"/></w:rPr></w:rPrDefault><w:pPrDefault><w:pPr><w:spacing w:after=\"140\" w:line=\"320\" w:lineRule=\"auto\"/></w:pPr></w:pPrDefault></w:docDefaults><w:style w:type=\"paragraph\" w:default=\"1\" w:styleId=\"Normal\"><w:name w:val=\"Normal\"/></w:style><w:style w:type=\"table\" w:default=\"1\" w:styleId=\"TableNormal\"><w:name w:val=\"Normal Table\"/><w:tblPr><w:tblInd w:w=\"0\" w:type=\"dxa\"/><w:tblCellMar><w:top w:w=\"60\" w:type=\"dxa\"/><w:left w:w=\"108\" w:type=\"dxa\"/><w:bottom w:w=\"60\" w:type=\"dxa\"/><w:right w:w=\"108\" w:type=\"dxa\"/></w:tblCellMar></w:tblPr></w:style>"
            + style("Title", "Title", 44, "<w:keepNext/><w:spacing w:after=\"240\"/>", bold) + style("Heading1", "heading 1", 34, h(1), bold) + style("Heading2", "heading 2", 29, h(2), bold) + style("Heading3", "heading 3", 25, h(3), bold)
            + style("ListParagraph", "List Paragraph", 24, "<w:spacing w:after=\"70\"/>") + style("Quote", "Quote", 24, "<w:ind w:left=\"420\" w:right=\"420\"/>", "<w:color w:val=\"4A5A63\"/>") + style("TableText", "Table Text", 22, "<w:spacing w:after=\"0\" w:line=\"270\" w:lineRule=\"auto\"/>")
            + style("Code", "Code", 20, "<w:spacing w:after=\"0\" w:line=\"250\" w:lineRule=\"auto\"/>", "<w:rFonts w:ascii=\"Consolas\" w:hAnsi=\"Consolas\" w:cs=\"Consolas\"/>")
            + "<w:style w:type=\"table\" w:styleId=\"TableGrid\"><w:name w:val=\"Table Grid\"/><w:basedOn w:val=\"TableNormal\"/><w:tblPr><w:tblBorders>" + ["top", "left", "bottom", "right", "insideH", "insideV"].map { "<w:\($0) w:val=\"single\" w:sz=\"4\" w:space=\"0\" w:color=\"B8C2C8\"/>" }.joined() + "</w:tblBorders></w:tblPr></w:style></w:styles>"
        func level(_ f: String, _ t: String) -> String { "<w:multiLevelType w:val=\"hybridMultilevel\"/><w:lvl w:ilvl=\"0\"><w:start w:val=\"1\"/><w:numFmt w:val=\"\(f)\"/><w:lvlText w:val=\"\(t)\"/><w:lvlJc w:val=\"left\"/><w:pPr><w:ind w:left=\"560\" w:hanging=\"360\"/></w:pPr></w:lvl>" }
        let nums = xml + "<w:numbering \(ns)><w:abstractNum w:abstractNumId=\"0\">\(level("bullet", "•"))</w:abstractNum><w:abstractNum w:abstractNumId=\"1\">\(level("decimal", "%1."))</w:abstractNum><w:num w:numId=\"1\"><w:abstractNumId w:val=\"0\"/></w:num>" + (lists >= 2 ? (2...lists).map { "<w:num w:numId=\"\($0)\"><w:abstractNumId w:val=\"1\"/><w:lvlOverride w:ilvl=\"0\"><w:startOverride w:val=\"1\"/></w:lvlOverride></w:num>" }.joined() : "") + "</w:numbering>"
        let arabic = rtl(text)
        var z = ZipWriter()
        z.add("[Content_Types].xml", xml + "<Types xmlns=\"\(pack)/content-types\"><Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/><Default Extension=\"xml\" ContentType=\"application/xml\"/>" + [("document", "document.main"), ("styles", "styles"), ("numbering", "numbering"), ("footer1", "footer")].map { "<Override PartName=\"/word/\($0.0).xml\" ContentType=\"application/vnd.openxmlformats-officedocument.wordprocessingml.\($0.1)+xml\"/>" }.joined() + "</Types>")
        z.add("_rels/.rels", rels([("officeDocument", "word/document.xml")]))
        z.add("word/_rels/document.xml.rels", rels([("styles", "styles.xml"), ("numbering", "numbering.xml"), ("footer", "footer1.xml")]))
        z.add("word/styles.xml", styles); z.add("word/numbering.xml", nums)
        z.add("word/footer1.xml", xml + "<w:ftr \(ns)><w:p><w:pPr><w:jc w:val=\"center\"/></w:pPr><w:r><w:rPr><w:sz w:val=\"18\"/></w:rPr><w:fldChar w:fldCharType=\"begin\"/></w:r><w:r><w:instrText xml:space=\"preserve\"> PAGE </w:instrText></w:r><w:r><w:fldChar w:fldCharType=\"end\"/></w:r></w:p></w:ftr>")
        z.add("word/document.xml", xml + "<w:document \(ns)><w:body>\(body)<w:sectPr><w:footerReference w:type=\"default\" r:id=\"rId3\"/><w:pgSz w:w=\"11906\" w:h=\"16838\"/><w:pgMar w:top=\"1300\" w:right=\"1440\" w:bottom=\"1300\" w:left=\"1440\" w:header=\"700\" w:footer=\"600\" w:gutter=\"0\"/>" + (arabic ? "<w:bidi/>" : "") + "</w:sectPr></w:body></w:document>")
        return z.data
    }
    private static func rels(_ l: [(String, String)]) -> String { xml + "<Relationships xmlns=\"\(pack)/relationships\">" + l.enumerated().map { "<Relationship Id=\"rId\($0.offset + 1)\" Type=\"\(office)/\($0.element.0)\" Target=\"\($0.element.1)\"/>" }.joined() + "</Relationships>" }

    // MARK: باوربوينت
    struct Slide: Equatable { var title: String; var items: [String]; var cover = false; var table: [[String]]? }
    static func slides(_ text: String) -> [Slide] {
        let b = Block.parse(text); var out: [Slide] = []
        for (i, x) in b.enumerated() {
            switch x {
            case .head(let n, let t):
                let t = plain(t).replacingOccurrences(of: "^(ال)?شريحة\\s*\\d*\\s*[:：.-]\\s*", with: "", options: .regularExpression)
                // عنوان كبير في البداية غلاف، والعنوان الفرعي داخل شريحة سطر فيها
                if n == 3, let l = out.last, !l.cover, b.contains(where: { if case .head(let k, _) = $0 { return k == 2 }; return false }) { out[out.count - 1].items.append("**\(t)**") }
                else { out.append(Slide(title: t, items: [], cover: i == 0 && n == 1)) }
            case .para(let t), .bullet(let t), .quote(let t), .number(_, let t):
                if out.isEmpty { out.append(Slide(title: plain(String(t.prefix(70))), items: [], cover: true)) }
                else if out.last!.cover, out.last!.items.count >= 2 { out.append(Slide(title: out.last!.title, items: [t])) }
                else { out[out.count - 1].items.append(t) }
            case .table(let r): if out.isEmpty || out.last!.table != nil || out.last!.cover { out.append(Slide(title: out.last?.title ?? "", items: [])) }; out[out.count - 1].table = r
            case .code: break
            }
        }
        // شريحة مزدحمة تُقسم
        return out.flatMap { s -> [Slide] in
            if s.cover { return [s] }
            var parts: [[String]] = [[]], size = 0
            for t in s.items { let c = t.count + 25; if parts.last!.count >= 6 || (size + c > 520 && !parts.last!.isEmpty) { parts.append([]); size = 0 }; parts[parts.count - 1].append(t); size += c }
            var r = parts.enumerated().map { Slide(title: $0.offset == 0 ? s.title : s.title + " (تابع)", items: $0.element) }
            if let t = s.table { if r[0].items.isEmpty { r[0].table = t } else { r.append(Slide(title: s.title, items: [], table: t)) } }
            return r
        }
    }
    static func powerpoint(_ text: String) -> Data {
        let s = slides(text), a = "http://schemas.openxmlformats.org/drawingml/2006/main"
        let ns = "xmlns:a=\"\(a)\" xmlns:r=\"\(office)\" xmlns:p=\"http://schemas.openxmlformats.org/presentationml/2006/main\""
        func para(_ t: String, _ size: Int, _ color: String, bold: Bool = false, bullet: Bool = false, space: Int = 0) -> String {
            let r = rtl(t), font = "<a:latin typeface=\"Calibri\"/><a:cs typeface=\"Arial\"/>"
            return "<a:p><a:pPr algn=\"\(r ? "r" : "l")\" rtl=\"\(r ? 1 : 0)\"" + (bullet ? " mar\(r ? "R" : "L")=\"342900\" indent=\"-342900\"" : "") + "><a:lnSpc><a:spcPct val=\"110000\"/></a:lnSpc><a:spcBef><a:spcPts val=\"\(space)\"/></a:spcBef>" + (bullet ? "<a:buClr><a:srgbClr val=\"C0472B\"/></a:buClr><a:buFont typeface=\"Arial\"/><a:buChar char=\"•\"/>" : "<a:buNone/>") + "</a:pPr>"
                + runs(t).map { "<a:r><a:rPr lang=\"\(r ? "ar-AE" : "en-US")\" sz=\"\(size)\" b=\"\($0.1 || bold ? 1 : 0)\" dirty=\"0\"><a:solidFill><a:srgbClr val=\"\(color)\"/></a:solidFill>\(font)</a:rPr><a:t>\(esc($0.0))</a:t></a:r>" }.joined() + "</a:p>"
        }
        func box(_ id: Int, _ name: String, _ x: Int, _ y: Int, _ w: Int, _ h: Int, _ paras: String, anchor: String = "t", ph: String = "") -> String {
            "<p:sp><p:nvSpPr><p:cNvPr id=\"\(id)\" name=\"\(name)\"/><p:cNvSpPr/><p:nvPr>\(ph)</p:nvPr></p:nvSpPr><p:spPr><a:xfrm><a:off x=\"\(x)\" y=\"\(y)\"/><a:ext cx=\"\(w)\" cy=\"\(h)\"/></a:xfrm><a:prstGeom prst=\"rect\"><a:avLst/></a:prstGeom></p:spPr><p:txBody><a:bodyPr wrap=\"square\" lIns=\"0\" rIns=\"0\" tIns=\"0\" bIns=\"0\" anchor=\"\(anchor)\"><a:normAutofit/></a:bodyPr><a:lstStyle/>\(paras.isEmpty ? "<a:p/>" : paras)</p:txBody></p:sp>"
        }
        func bar(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ c: String) -> String { "<p:sp><p:nvSpPr><p:cNvPr id=\"9\" name=\"شريط\"/><p:cNvSpPr/><p:nvPr/></p:nvSpPr><p:spPr><a:xfrm><a:off x=\"\(x)\" y=\"\(y)\"/><a:ext cx=\"\(w)\" cy=\"\(h)\"/></a:xfrm><a:prstGeom prst=\"rect\"><a:avLst/></a:prstGeom><a:solidFill><a:srgbClr val=\"\(c)\"/></a:solidFill><a:ln><a:noFill/></a:ln></p:spPr></p:sp>" }
        let tree = "<p:nvGrpSpPr><p:cNvPr id=\"1\" name=\"\"/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr><a:xfrm><a:off x=\"0\" y=\"0\"/><a:ext cx=\"0\" cy=\"0\"/><a:chOff x=\"0\" y=\"0\"/><a:chExt cx=\"0\" cy=\"0\"/></a:xfrm></p:grpSpPr>"
        func back(_ c: String) -> String { "<p:bg><p:bgPr><a:solidFill><a:srgbClr val=\"\(c)\"/></a:solidFill><a:effectLst/></p:bgPr></p:bg>" }
        let W = 12192000, M = 820000
        func slide(_ i: Int, _ s: Slide) -> String {
            var x = "", bg = "FFFFFF"
            if s.cover {
                bg = "1F3540"
                x = box(2, "العنوان", M, 1900000, W - 2 * M, 2000000, para(s.title, s.title.count > 45 ? 4000 : 5200, "FFFFFF", bold: true), anchor: "b", ph: "<p:ph type=\"title\"/>")
                    + box(3, "النص", M, 4250000, W - 2 * M, 1500000, s.items.map { para($0, 2200, "D5DEE3", space: 600) }.joined())
            } else {
                let c = s.items.reduce(0) { $0 + $1.count }, size = c > 420 ? 2000 : c > 260 ? 2200 : 2600
                x = box(2, "العنوان", M, 480000, W - 2 * M, 1000000, para(s.title, s.title.count > 55 ? 2800 : 3400, "1F3540", bold: true), anchor: "ctr", ph: "<p:ph type=\"title\"/>")
                if let t = s.table {
                    let n = t.map(\.count).max() ?? 1, cw = (W - 2 * M) / n, r = rtl(t.first?.first ?? ""), rh = min(620000, 4700000 / max(1, t.count)), fs = t.count > 9 ? 1300 : n > 4 ? 1500 : 1800
                    x += "<p:graphicFrame><p:nvGraphicFramePr><p:cNvPr id=\"4\" name=\"جدول\"/><p:cNvGraphicFramePr/><p:nvPr/></p:nvGraphicFramePr><p:xfrm><a:off x=\"\(M)\" y=\"1700000\"/><a:ext cx=\"\(cw * n)\" cy=\"\(rh * t.count)\"/></p:xfrm>"
                    x += "<a:graphic><a:graphicData uri=\"http://schemas.openxmlformats.org/drawingml/2006/table\"><a:tbl><a:tblPr firstRow=\"1\"/><a:tblGrid>"
                    x += String(repeating: "<a:gridCol w=\"\(cw)\"/>", count: n) + "</a:tblGrid>"
                    for (k, row) in t.enumerated() {
                        let fill: String = k == 0 ? "1F3540" : k % 2 == 0 ? "EEF2F4" : "FFFFFF", ink: String = k == 0 ? "FFFFFF" : "26343C"
                        x += "<a:tr h=\"\(rh)\">"
                        for j in (r ? Array((0..<n).reversed()) : Array(0..<n)) {
                            let text: String = j < row.count && !row[j].isEmpty ? row[j] : " ", body: String = para(text, fs, ink, bold: k == 0)
                            x += "<a:tc><a:txBody><a:bodyPr/><a:lstStyle/>\(body)</a:txBody><a:tcPr anchor=\"ctr\"><a:solidFill><a:srgbClr val=\"\(fill)\"/></a:solidFill></a:tcPr></a:tc>"
                        }
                        x += "</a:tr>"
                    }
                    x += "</a:tbl></a:graphicData></a:graphic></p:graphicFrame>"
                } else {
                    x += box(3, "النص", M, 1700000, W - 2 * M, 4350000, s.items.map { para($0, size, "26343C", bullet: s.items.count > 1, space: 1000) }.joined())
                }
                x += box(5, "الرقم", M, 6330000, 900000, 300000, "<a:p><a:pPr algn=\"l\"/><a:r><a:rPr lang=\"en-US\" sz=\"1200\"><a:solidFill><a:srgbClr val=\"7A8891\"/></a:solidFill></a:rPr><a:t>\(i + 1)</a:t></a:r></a:p>")
            }
            return xml + "<p:sld \(ns)><p:cSld>\(back(bg))<p:spTree>\(tree)\(x)</p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sld>"
        }
        let n = max(1, s.count), list = s.isEmpty ? [Slide(title: "عرض", items: [], cover: true)] : s
        var z = ZipWriter(); let ct = "application/vnd.openxmlformats-officedocument."
        z.add("[Content_Types].xml", xml + "<Types xmlns=\"\(pack)/content-types\"><Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/><Default Extension=\"xml\" ContentType=\"application/xml\"/><Override PartName=\"/ppt/presentation.xml\" ContentType=\"\(ct)presentationml.presentation.main+xml\"/><Override PartName=\"/ppt/slideMasters/slideMaster1.xml\" ContentType=\"\(ct)presentationml.slideMaster+xml\"/><Override PartName=\"/ppt/slideLayouts/slideLayout1.xml\" ContentType=\"\(ct)presentationml.slideLayout+xml\"/><Override PartName=\"/ppt/theme/theme1.xml\" ContentType=\"\(ct)theme+xml\"/>" + (1...n).map { "<Override PartName=\"/ppt/slides/slide\($0).xml\" ContentType=\"\(ct)presentationml.slide+xml\"/>" }.joined() + "</Types>")
        z.add("_rels/.rels", rels([("officeDocument", "ppt/presentation.xml")]))
        z.add("ppt/presentation.xml", xml + "<p:presentation \(ns) rtl=\"1\"><p:sldMasterIdLst><p:sldMasterId id=\"2147483648\" r:id=\"rId1\"/></p:sldMasterIdLst><p:sldIdLst>" + (1...n).map { "<p:sldId id=\"\(255 + $0)\" r:id=\"rId\($0 + 2)\"/>" }.joined() + "</p:sldIdLst><p:sldSz cx=\"12192000\" cy=\"6858000\"/><p:notesSz cx=\"6858000\" cy=\"9144000\"/></p:presentation>")
        z.add("ppt/_rels/presentation.xml.rels", rels([("slideMaster", "slideMasters/slideMaster1.xml"), ("theme", "theme/theme1.xml")] + (1...n).map { ("slide", "slides/slide\($0).xml") }))
        let ph = box(2, "العنوان", M, 480000, W - 2 * M, 1000000, "", anchor: "ctr", ph: "<p:ph type=\"title\"/>")
        z.add("ppt/slideMasters/slideMaster1.xml", xml + "<p:sldMaster \(ns)><p:cSld>\(back("FFFFFF"))<p:spTree>\(tree)\(ph)</p:spTree></p:cSld><p:clrMap bg1=\"lt1\" tx1=\"dk1\" bg2=\"lt2\" tx2=\"dk2\" accent1=\"accent1\" accent2=\"accent2\" accent3=\"accent3\" accent4=\"accent4\" accent5=\"accent5\" accent6=\"accent6\" hlink=\"hlink\" folHlink=\"folHlink\"/><p:sldLayoutIdLst><p:sldLayoutId id=\"2147483649\" r:id=\"rId1\"/></p:sldLayoutIdLst><p:txStyles><p:titleStyle/><p:bodyStyle/><p:otherStyle/></p:txStyles></p:sldMaster>")
        z.add("ppt/slideMasters/_rels/slideMaster1.xml.rels", rels([("slideLayout", "../slideLayouts/slideLayout1.xml"), ("theme", "../theme/theme1.xml")]))
        z.add("ppt/slideLayouts/slideLayout1.xml", xml + "<p:sldLayout \(ns) type=\"titleOnly\" preserve=\"1\"><p:cSld name=\"عنوان ونص\"><p:spTree>\(tree)\(ph)</p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sldLayout>")
        z.add("ppt/slideLayouts/_rels/slideLayout1.xml.rels", rels([("slideMaster", "../slideMasters/slideMaster1.xml")]))
        let col = [("dk1", "26343C"), ("lt1", "FFFFFF"), ("dk2", "1F3540"), ("lt2", "EEF2F4"), ("accent1", "C0472B"), ("accent2", "1F3540"), ("accent3", "3E7C8C"), ("accent4", "D99A4E"), ("accent5", "6B8E6E"), ("accent6", "7A8891"), ("hlink", "3E7C8C"), ("folHlink", "7A8891")].map { "<a:\($0.0)><a:srgbClr val=\"\($0.1)\"/></a:\($0.0)>" }.joined()
        let fo = "<a:latin typeface=\"Calibri\"/><a:ea typeface=\"\"/><a:cs typeface=\"Arial\"/>", fill = "<a:solidFill><a:schemeClr val=\"phClr\"/></a:solidFill>", ln = "<a:ln w=\"6350\">\(fill)</a:ln>", ef = "<a:effectStyle><a:effectLst/></a:effectStyle>"
        z.add("ppt/theme/theme1.xml", xml + "<a:theme xmlns:a=\"\(a)\" name=\"عقلي\"><a:themeElements><a:clrScheme name=\"عقلي\">\(col)</a:clrScheme><a:fontScheme name=\"عقلي\"><a:majorFont>\(fo)</a:majorFont><a:minorFont>\(fo)</a:minorFont></a:fontScheme><a:fmtScheme name=\"عقلي\"><a:fillStyleLst>\(fill + fill + fill)</a:fillStyleLst><a:lnStyleLst>\(ln + ln + ln)</a:lnStyleLst><a:effectStyleLst>\(ef + ef + ef)</a:effectStyleLst><a:bgFillStyleLst>\(fill + fill + fill)</a:bgFillStyleLst></a:fmtScheme></a:themeElements></a:theme>")
        for (i, x) in list.enumerated() { z.add("ppt/slides/slide\(i + 1).xml", slide(i, x)); z.add("ppt/slides/_rels/slide\(i + 1).xml.rels", rels([("slideLayout", "../slideLayouts/slideLayout1.xml")])) }
        return z.data
    }

    // MARK: صفحة للطباعة
    static func html(_ text: String) -> String {
        func t(_ s: String) -> String { runs(s).map { $0.1 ? "<b>\(esc($0.0))</b>" : esc($0.0) }.joined() }
        var b = "", list = ""
        func close() { if !list.isEmpty { b += "</\(list)>"; list = "" } }
        for x in Block.parse(text) {
            switch x { case .bullet: if list != "ul" { close(); b += "<ul>"; list = "ul" }
            case .number(let n, _): if list != "ol" { close(); b += "<ol start=\"\(n)\">"; list = "ol" }
            default: close() }
            switch x {
            case .head(let n, let s): b += "<h\(n)>\(t(s))</h\(n)>"
            case .para(let s): b += "<p dir=\"auto\">\(t(s))</p>"
            case .quote(let s): b += "<blockquote>\(t(s))</blockquote>"
            case .bullet(let s), .number(_, let s): b += "<li>\(t(s))</li>"
            case .code(let s): b += "<pre dir=\"ltr\">\(s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;"))</pre>"
            case .table(let r): b += "<table>" + r.enumerated().map { k, row in "<tr>" + row.map { k == 0 ? "<th>\(t($0))</th>" : "<td>\(t($0))</td>" }.joined() + "</tr>" }.joined() + "</table>"
            }
        }
        close()
        return "<html dir=\"\(rtl(text) ? "rtl" : "ltr")\"><head><meta charset=\"utf-8\"><style>body{font:12pt/1.75 -apple-system,Arial;color:#1c262b}h1{font-size:21pt;color:#1F3540}h2{font-size:16pt;color:#1F3540}h3{font-size:13pt;color:#1F3540}table{border-collapse:collapse;width:100%}td,th{border:1px solid #b8c2c8;padding:5pt;text-align:start}th{background:#e6ecef}blockquote{color:#4a5a63;margin:0 14pt}pre{font:10pt Menlo;white-space:pre-wrap}</style></head><body>\(b)</body></html>"
    }

    // MARK: قراءة العروض والجداول
    static func readSlides(_ d: Data) -> String? {
        guard let z = Zip(d) else { return nil }
        let n = z.names.filter { $0.range(of: "^ppt/slides/slide\\d+\\.xml$", options: .regularExpression) != nil }.sorted { $0.count == $1.count ? $0 < $1 : $0.count < $1.count }
        guard !n.isEmpty else { return nil }
        return n.enumerated().map { i, f in "## الشريحة \(i + 1)\n" + String(decoding: z.read(f) ?? Data(), as: UTF8.self).components(separatedBy: "</a:p>").map { $0.all("<a:t>(.*?)</a:t>").map { $0[1] }.joined().entities }.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.joined(separator: "\n") }.joined(separator: "\n\n")
    }
    static func readSheet(_ d: Data) -> String? {
        guard let z = Zip(d), z.names.contains(where: { $0.hasPrefix("xl/worksheets/") }) else { return nil }
        let shared = z.read("xl/sharedStrings.xml").map { String(decoding: $0, as: UTF8.self).all("<si>(.*?)</si>").map { $0[1].all("<t[^>]*>(.*?)</t>").map { $0[1] }.joined().entities } } ?? []
        let names = z.read("xl/workbook.xml").map { String(decoding: $0, as: UTF8.self).all("<sheet [^>]*name=\"([^\"]*)\"").map { $0[1].entities } } ?? []
        let f = z.names.filter { $0.range(of: "^xl/worksheets/sheet\\d+\\.xml$", options: .regularExpression) != nil }.sorted { $0.count == $1.count ? $0 < $1 : $0.count < $1.count }
        return f.enumerated().map { i, n in
            let rows = String(decoding: z.read(n) ?? Data(), as: UTF8.self).all("<row[^>]*>(.*?)</row>").prefix(3000).map { r in
                r[1].all("<c ([^>]*?)(?:/>|>(.*?)</c>)").map { c -> String in
                    let v = c[2].all("<v>(.*?)</v>").first?[1] ?? c[2].all("<t[^>]*>(.*?)</t>").map { $0[1] }.joined()
                    return c[1].contains("t=\"s\"") ? Int(v).flatMap { shared.indices.contains($0) ? shared[$0] : nil } ?? "" : v.entities
                }.joined(separator: " | ")
            }.filter { !$0.replacingOccurrences(of: "[| ]", with: "", options: .regularExpression).isEmpty }
            return "## ورقة \(names.indices.contains(i) ? names[i] : "\(i + 1)")\n" + rows.joined(separator: "\n")
        }.joined(separator: "\n\n")
    }
}
