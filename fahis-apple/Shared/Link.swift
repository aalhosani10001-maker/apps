import CryptoKit
import Foundation
import Network

/// الربط بين الآيفون والماك داخل الشبكة نفسها: مشفّر برمز من 6 أرقام يظهر على الماك
enum Link {
    static let service = "_fahismac._tcp"
    static func params(_ code: String) -> NWParameters {
        let tls = NWProtocolTLS.Options(), o = tls.securityProtocolOptions
        let k = HMAC<SHA256>.authenticationCode(for: Data("fahis-link-1".utf8), using: SymmetricKey(data: Data(code.utf8)))
        let key = k.withUnsafeBytes { DispatchData(bytes: $0) }, id = Data("fahis".utf8).withUnsafeBytes { DispatchData(bytes: $0) }
        sec_protocol_options_add_pre_shared_key(o, key as __DispatchData, id as __DispatchData)
        sec_protocol_options_append_tls_ciphersuite(o, tls_ciphersuite_t(rawValue: UInt16(TLS_PSK_WITH_AES_128_GCM_SHA256))!)
        sec_protocol_options_set_max_tls_protocol_version(o, .TLSv12)
        let tcp = NWProtocolTCP.Options(); tcp.enableKeepalive = true; tcp.keepaliveIdle = 5; tcp.connectionTimeout = 12; tcp.noDelay = true
        let p = NWParameters(tls: tls, tcp: tcp); p.includePeerToPeer = true; return p
    }
}

/// رسائل متتابعة: طول من 4 بايت ثم النص
final class Channel {
    let c: NWConnection; var onMessage: (([String: Any]) -> Void)?, onState: ((NWConnection.State) -> Void)?
    private let q: DispatchQueue
    init(_ c: NWConnection, _ q: DispatchQueue) { self.c = c; self.q = q }
    func start() { c.stateUpdateHandler = { [weak self] s in self?.onState?(s); if case .ready = s { self?.next() } }; c.start(queue: q) }
    func close() { c.stateUpdateHandler = nil; c.cancel() }
    func send(_ o: [String: Any]) {
        guard JSONSerialization.isValidJSONObject(o), let d = try? JSONSerialization.data(withJSONObject: o) else { return }
        var n = UInt32(d.count).bigEndian; c.send(content: Data(bytes: &n, count: 4) + d, completion: .contentProcessed { _ in })
    }
    private func next() {
        c.receive(minimumIncompleteLength: 4, maximumLength: 4) { [weak self] h, _, _, e in
            guard let s = self else { return }
            guard let h = h, h.count == 4, e == nil else { return s.fail() }
            let n = h.reduce(0) { $0 << 8 | Int($1) }; guard n > 0, n < 16 << 20 else { return s.fail() }
            s.c.receive(minimumIncompleteLength: n, maximumLength: n) { d, _, _, e in
                guard let d = d, d.count == n, e == nil else { return s.fail() }
                if let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] { s.onMessage?(o) }
                s.next()
            }
        }
    }
    private func fail() { onState?(.cancelled); close() }
}
