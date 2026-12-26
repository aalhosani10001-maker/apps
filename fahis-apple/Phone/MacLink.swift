import Foundation
import Network

/// البحث عن الماك القريب والاتصال به بالرمز
final class MacLink {
    static let shared = MacLink()
    var onEvent: ((String, [String: Any]) -> Void)?
    private var browser: NWBrowser?, found: [NWBrowser.Result] = [], ch: Channel?, timer: DispatchWorkItem?
    private let q = DispatchQueue(label: "maclink")

    private func name(_ r: NWBrowser.Result) -> String { if case .service(let n, _, _, _) = r.endpoint { return n }; return "" }
    func browse() {
        q.async {
            self.browser?.cancel(); let p = NWParameters(); p.includePeerToPeer = true
            let b = NWBrowser(for: .bonjour(type: Link.service, domain: nil), using: p)
            b.browseResultsChangedHandler = { r, _ in self.found = Array(r); self.onEvent?("found", ["macs": self.found.map(self.name).sorted()]) }
            b.stateUpdateHandler = { s in
                if case .waiting(let e) = s { self.onEvent?("found", ["macs": [], "err": "\(e)"]) } // غالباً إذن الشبكة المحلية مرفوض
                if case .failed(let e) = s { self.onEvent?("found", ["macs": [], "err": "\(e)"]) }
            }
            b.start(queue: self.q); self.browser = b
        }
    }
    func stopBrowse() { q.async { self.browser?.cancel(); self.browser = nil } }
    func connect(_ mac: String, host: String, port: Int, code: String) {
        q.async {
            self.drop(); let ep: NWEndpoint
            if !host.isEmpty, let p = NWEndpoint.Port(rawValue: UInt16(clamping: port)) { ep = .hostPort(host: NWEndpoint.Host(host), port: p) }
            else if let r = self.found.first(where: { self.name($0) == mac }) { ep = r.endpoint }
            else { self.onEvent?("link", ["st": "off", "err": "gone"]); return }
            let ch = Channel(NWConnection(to: ep, using: Link.params(code)), self.q); self.ch = ch
            var up = false
            ch.onMessage = { m in if let h = m["hello"] { up = true; self.timer?.cancel(); self.onEvent?("link", ["st": "on", "mac": h]) } else { self.onEvent?("mac", m) } }
            ch.onState = { [weak ch] s in
                guard ch === self.ch, ch != nil else { return }
                switch s {
                case .waiting(let e), .failed(let e):
                    var kind = "net"; if case .tls = e { kind = "code" }
                    if case .waiting = s, kind == "net" { return } // ننتظر الشبكة حتى تنتهي المهلة
                    self.drop(); self.onEvent?("link", ["st": "off", "err": up ? "lost" : kind, "raw": "\(e)"])
                case .cancelled: self.drop(); self.onEvent?("link", ["st": "off", "err": up ? "lost" : "code"])
                default: break
                }
            }
            self.onEvent?("link", ["st": "wait"]); ch.start()
            let t = DispatchWorkItem { if !up { self.drop(); self.onEvent?("link", ["st": "off", "err": "net"]) } }
            self.timer = t; self.q.asyncAfter(deadline: .now() + 15, execute: t)
        }
    }
    func send(_ m: [String: Any]) { q.async { self.ch?.send(m) } }
    func close() { q.async { self.drop(); self.onEvent?("link", ["st": "off"]) } }
    private func drop() { timer?.cancel(); let c = ch; ch = nil; c?.close() }
}
