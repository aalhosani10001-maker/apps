import Foundation
import Security
import UIKit

/// مستودع الفحوصات الخاص. كل الطلبات محصورة في مستودع واحد، والرمز لا يخرج من هذا الملف.
final class Cloud: NSObject, URLSessionTaskDelegate {
    private let repo = "ABDELAZIZ10001/kashif-scans"
    private var base: String {
        #if DEBUG
        if let b = UserDefaults.standard.string(forKey: "cloudBase") { return b }
        #endif
        return "https://huggingface.co"
    }
    private lazy var session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 30
        c.waitsForConnectivity = false
        return URLSession(configuration: c, delegate: self, delegateQueue: nil)
    }()
    private let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "com.abdelaziz.kashif", kSecAttrAccount as String: "hf"]
    private var token: String? {
        #if DEBUG
        if let t = UserDefaults.standard.string(forKey: "cloudToken") { return t }
        #endif
        var q = query; q[kSecReturnData as String] = true
        var r: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &r) == errSecSuccess, let d = r as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
    private func store(_ t: String?) -> Bool {
        SecItemDelete(query as CFDictionary)
        guard let t = t else { return true }
        var q = query
        q[kSecValueData as String] = Data(t.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }
    typealias Done = (_ why: String?, _ body: String) -> Void

    func run(_ op: String, _ b: [String: Any], from vc: UIViewController, _ done: @escaping Done) {
        switch op {
        case "setup": setup(vc, done)
        case "forget": _ = store(nil); done(nil, "")
        case "put":
            guard let files = b["files"] as? [[String: Any]] else { return done("fail", "") }
            var lines: [[String: Any]] = [["key": "header", "value": ["summary": b["summary"] as? String ?? "scan", "description": ""]]]
            for f in files {
                guard let p = f["path"] as? String, let t = f["text"] as? String, ok(p) else { return done("fail", "") }
                lines.append(["key": "file", "value": ["path": p, "encoding": "base64", "content": Data(t.utf8).base64EncodedString()]])
            }
            let body = lines.compactMap { try? JSONSerialization.data(withJSONObject: $0) }.map { String(decoding: $0, as: UTF8.self) }.joined(separator: "\n")
            send("/api/datasets/\(repo)/commit/main", body: Data(body.utf8), token: token, done)
        case "list": send("/api/datasets/\(repo)/tree/main/replies", body: nil, token: token) { w, t in w == "404" ? done(nil, "[]") : done(w, t) }
        case "get":
            guard let p = b["path"] as? String, ok(p) else { return done("fail", "") }
            send("/datasets/\(repo)/resolve/main/\(p)", body: nil, token: token, done)
        default: done("fail", "")
        }
    }
    private func ok(_ p: String) -> Bool { p.range(of: "^(latest\\.md|(scans|replies)/[A-Za-z0-9_.-]+)$", options: .regularExpression) != nil && !p.contains("..") }
    private func send(_ path: String, body: Data?, token t: String?, _ done: @escaping Done) {
        guard let t = t, !t.isEmpty else { return done("auth", "") }
        guard let u = URL(string: base + path) else { return done("fail", "") }
        var r = URLRequest(url: u)
        r.cachePolicy = .reloadIgnoringLocalCacheData
        r.setValue("Bearer \(t)", forHTTPHeaderField: "Authorization")
        if let b = body { r.httpMethod = "POST"; r.httpBody = b; r.setValue("application/x-ndjson", forHTTPHeaderField: "Content-Type") }
        session.dataTask(with: r) { d, p, e in
            if let e = e as NSError? { return done([NSURLErrorTimedOut].contains(e.code) ? "timeout" : e.domain == NSURLErrorDomain ? "offline" : "fail", "") }
            let c = (p as? HTTPURLResponse)?.statusCode ?? 0
            let text = String(decoding: d ?? Data(), as: UTF8.self)
            done((200..<300).contains(c) ? nil : c == 401 || c == 403 ? "auth" : c == 404 ? "404" : "http \(c) \(text.prefix(120))", text)
        }.resume()
    }
    /// الرمز ينتقل مع التحويل داخل نفس الموقع فقط
    func urlSession(_ s: URLSession, task: URLSessionTask, willPerformHTTPRedirection h: HTTPURLResponse, newRequest r: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        var n = r
        let same = r.url?.host == task.originalRequest?.url?.host && r.url?.scheme == task.originalRequest?.url?.scheme
        n.setValue(same ? task.originalRequest?.value(forHTTPHeaderField: "Authorization") : nil, forHTTPHeaderField: "Authorization")
        completionHandler(n)
    }
    private func setup(_ vc: UIViewController, _ done: @escaping Done) {
        let a = UIAlertController(title: "الربط مع كلود", message: "الصق الرمز الخاص بمستودع الفحوصات", preferredStyle: .alert)
        a.addTextField { $0.isSecureTextEntry = true; $0.autocorrectionType = .no; $0.autocapitalizationType = .none; $0.textContentType = .password }
        a.addAction(UIAlertAction(title: "إلغاء", style: .cancel) { _ in done("cancel", "") })
        a.addAction(UIAlertAction(title: "اربط", style: .default) { [weak a] _ in
            let t = (a?.textFields?.first?.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            // نجرب الكتابة فعلاً: رمز القراءة وحده لا يكفي
            let l1 = "{\"key\":\"header\",\"value\":{\"summary\":\"link\",\"description\":\"\"}}", l2 = "{\"key\":\"file\",\"value\":{\"path\":\"scans/link.txt\",\"encoding\":\"utf-8\",\"content\":\"\(Int(Date().timeIntervalSince1970))\"}}"
            self.send("/api/datasets/\(self.repo)/commit/main", body: Data((l1 + "\n" + l2).utf8), token: t) { w, b in
                if w != nil { return done(w == "404" ? "auth" : w, b) }
                done(self.store(t) ? nil : "fail", "")
            }
        })
        vc.present(a, animated: true)
    }
}
