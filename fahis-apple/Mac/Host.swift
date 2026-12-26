import AppKit
import LocalAuthentication
import Network

enum Touch {
    static func verify(_ r: @escaping ([String: Any]) -> Void) {
        let c = LAContext(); var e: NSError?
        guard c.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &e) else { return r(["done": true, "ok": false, "code": e?.code ?? 0, "type": c.biometryType.rawValue]) }
        c.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "تجربة حساس البصمة") { ok, e in r(["done": true, "ok": ok, "code": (e as NSError?)?.code ?? 0, "type": c.biometryType.rawValue]) }
    }
}

/// يستقبل الآيفون. لا يعمل إلا بعد أن يفتح المستخدم صفحة الربط، والرمز يتغيّر كل مرة.
final class PhoneHost {
    static let shared = PhoneHost()
    private var listener: NWListener?, chans: [Channel] = []
    private let q = DispatchQueue(label: "phone")
    private(set) var code = ""
    var onState: (([String: Any]) -> Void)?

    func start(code fixed: String? = nil, port: UInt16 = 0) {
        q.async {
            if self.listener != nil { return self.report() }
            self.code = fixed ?? String(format: "%06d", Int.random(in: 0...999_999))
            guard let l = try? NWListener(using: Link.params(self.code), on: NWEndpoint.Port(rawValue: port) ?? .any) else { self.onState?(["err": "listener"]); return }
            l.service = NWListener.Service(name: PhoneHost.name, type: Link.service)
            l.serviceRegistrationUpdateHandler = { c in if case .add = c { self.seen = true } else { self.seen = false }; NSLog("fahis service %@", "\(c)"); self.report() }
            l.stateUpdateHandler = { s in NSLog("fahis listener %@", "\(s)"); if case .failed(let e) = s { self.listener = nil; self.onState?(["err": "\(e)"]) } else { self.report() } }
            l.newConnectionHandler = { c in self.accept(c) }
            l.start(queue: self.q); self.listener = l
        }
    }
    func stop() { q.async { self.listener?.cancel(); self.listener = nil; self.chans.forEach { $0.close() }; self.chans = []; self.report() } }
    private func accept(_ c: NWConnection) {
        let ch = Channel(c, q), who = UUID().uuidString
        ch.onMessage = { m in Core.shared.handle(m, from: who) { [weak ch] d in ch?.send(d) } }
        ch.onState = { [weak self, weak ch] s in
            switch s {
            case .ready: if let ch = ch { self?.chans.append(ch); ch.send(["hello": ["name": PhoneHost.name, "model": Live.sysctl("hw.model")]]); self?.report() }
            case .failed, .cancelled:
                if let i = self?.chans.firstIndex(where: { $0 === ch }) { self?.chans.remove(at: i); Core.shared.stop(who) }; self?.pending[who] = nil; self?.report()
            default: break
            }
        }
        pending[who] = ch; ch.start()
    }
    /// ظهر الماك فعلاً للأجهزة القريبة؟ إن لم يظهر يبقى الربط بالعنوان
    private var seen = false
    private var pending: [String: Channel] = [:]
    private func report() { onState?(["on": listener != nil, "code": code, "seen": seen, "phones": chans.count, "port": Int(listener?.port?.rawValue ?? 0), "ip": PhoneHost.ip()]) }
    /// اسم الخدمة حده 63 بايت، والحرف العربي يأخذ اثنين: الاسم الأطول لا يظهر أبداً
    static var name: String { var n = Foundation.Host.current().localizedName ?? "Mac"; while n.utf8.count > 60 { n.removeLast() }; return n }
    static func ip() -> String {
        var p: UnsafeMutablePointer<ifaddrs>?; guard getifaddrs(&p) == 0 else { return "" }; defer { freeifaddrs(p) }
        var best = ""; var c = p
        while let i = c { defer { c = i.pointee.ifa_next }
            guard let a = i.pointee.ifa_addr, a.pointee.sa_family == UInt8(AF_INET) else { continue }
            let n = String(cString: i.pointee.ifa_name); guard n.hasPrefix("en") else { continue }
            var h = [CChar](repeating: 0, count: Int(NI_MAXHOST)); getnameinfo(a, socklen_t(a.pointee.sa_len), &h, socklen_t(h.count), nil, 0, NI_NUMERICHOST)
            let s = String(cString: h); if best.isEmpty || n == "en0" { best = s }
        }
        return best
    }
}
