import UIKit
import WebKit

/// يحوّل تقرير الصفحة إلى ملف بصفحات بمقاس الورق مع ترقيم
final class PDFMaker: UIPrintPageRenderer {
    static func make(_ web: WKWebView, name: String) throws -> URL {
        let r = PDFMaker(), page = CGRect(x: 0, y: 0, width: 595.2, height: 841.8)
        r.addPrintFormatter(web.viewPrintFormatter(), startingAtPageAt: 0)
        r.setValue(page, forKey: "paperRect")
        r.setValue(page.inset(by: UIEdgeInsets(top: 32, left: 32, bottom: 44, right: 32)), forKey: "printableRect")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name + ".pdf")
        let data = NSMutableData()
        UIGraphicsBeginPDFContextToData(data, page, [kCGPDFContextTitle as String: name])
        let n = r.numberOfPages
        r.prepare(forDrawingPages: NSRange(location: 0, length: n))
        for i in 0..<n {
            UIGraphicsBeginPDFPage()
            r.drawPage(at: i, in: UIGraphicsGetPDFContextBounds())
            let s = "\(i + 1) / \(n)" as NSString
            let a: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 9), .foregroundColor: UIColor(red: 0.32, green: 0.43, blue: 0.47, alpha: 1)]
            let w = s.size(withAttributes: a).width
            s.draw(at: CGPoint(x: (page.width - w) / 2, y: page.height - 30), withAttributes: a)
        }
        UIGraphicsEndPDFContext()
        guard n > 0, data.length > 1000 else { throw NSError(domain: "pdf", code: n) }
        try data.write(to: url, options: .atomic)
        return url
    }
}
