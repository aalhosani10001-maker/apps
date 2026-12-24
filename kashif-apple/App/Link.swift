import CoreBluetooth
import Foundation
import Network

/// قناة نصية مع قطعة الفحص: بلوتوث منخفض الطاقة أو واي فاي. كل العمل على الخيط الرئيسي.
final class Link: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    var send: ((String, [String: Any]) -> Void)?
    private var central: CBCentralManager?
    private var seen: [UUID: CBPeripheral] = [:]
    private var shown: [UUID: Date] = [:]
    private var wantScan = false
    private var wantID: UUID?
    private var dev: CBPeripheral?
    private var tx: CBCharacteristic?
    private var rx: CBCharacteristic?
    private var waiting = 0
    private var out: [Data] = []
    private var opened = false
    private var timer: Timer?
    private var tcp: NWConnection?
    // خدمات القطع المعروفة: الخدمة، الاستقبال، الإرسال
    private let known: [(String, String, String)] = [("FFF0", "FFF1", "FFF2"), ("FFE0", "FFE1", "FFE1"), ("18F0", "2AF0", "2AF1"),
        ("E7810A71-73AE-499D-8C15-FAA9AEF0C3F2", "BEF8D6C9-9C21-4C9E-B632-BD58C1009F9F", "BEF8D6C9-9C21-4C9E-B632-BD58C1009F9F"),
        ("49535343-FE7D-4AE5-8FA9-9FAFD205E455", "49535343-1E4D-4BD9-BA61-23C647249616", "49535343-8841-43F4-A8D4-ECBE34729BB3"),
        ("6E400001-B5A3-F393-E0A9-E50E24DCCA9E", "6E400003-B5A3-F393-E0A9-E50E24DCCA9E", "6E400002-B5A3-F393-E0A9-E50E24DCCA9E")]
    private let names = ["OBD", "ELM", "VLINK", "V-LINK", "VEEPEAK", "CARISTA", "VGATE", "ICAR", "KONNWEI", "TREYO", "SCAN", "LELINK", "IOS-VLINK"]

    // MARK: بلوتوث
    func scan() {
        wantScan = true
        if central == nil { central = CBCentralManager(delegate: self, queue: .main); return }
        begin()
    }
    func stopScan() { wantScan = false; central?.stopScan() }
    private func begin() {
        guard let c = central else { return }
        switch c.state {
        case .poweredOn:
            if let id = wantID { wantID = nil; connect(id: id) }
            if wantScan {
                shown = [:]
                // قطعة شابكة أصلاً مع الآيفون ما تعلن عن نفسها
                for p in c.retrieveConnectedPeripherals(withServices: known.map { CBUUID(string: $0.0) }) { show(p, name: p.name, services: ["x"], rssi: -30) }
                c.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
            }
        case .poweredOff: send?("ble", ["why": "off"]); if wantID != nil { wantID = nil; closed("off", "") }
        case .unauthorized: send?("ble", ["why": "denied"]); if wantID != nil { wantID = nil; closed("denied", "") }
        default: break
        }
    }
    func centralManagerDidUpdateState(_ c: CBCentralManager) { if c.state != .poweredOn && dev != nil { closed("off", "") }; begin() }
    private func show(_ p: CBPeripheral, name: String?, services: [String], rssi: Int) {
        seen[p.identifier] = p
        let n = name ?? "", up = n.uppercased()
        let ok = services.contains("x") || services.contains { s in known.contains { $0.0 == s } } || names.contains { up.contains($0) }
        send?("dev", ["id": p.identifier.uuidString, "name": n, "rssi": rssi, "ok": ok ? 1 : 0])
    }
    func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral, advertisementData a: [String: Any], rssi: NSNumber) {
        let s = ((a[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID]) ?? []).map { $0.uuidString.uppercased() }
        show(p, name: (a[CBAdvertisementDataLocalNameKey] as? String) ?? p.name, services: s, rssi: rssi.intValue)
    }
    func connect(id: UUID) {
        guard let c = central else { wantID = id; central = CBCentralManager(delegate: self, queue: .main); return }
        guard c.state == .poweredOn else { if c.state == .unknown || c.state == .resetting { wantID = id } else { closed(c.state == .unauthorized ? "denied" : "off", "") }; return }
        close(); stopScan()
        guard let p = seen[id] ?? c.retrievePeripherals(withIdentifiers: [id]).first else { return closed("gone", "not found") }
        dev = p; p.delegate = self; c.connect(p); arm(15)
    }
    private func arm(_ s: TimeInterval) {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: s, repeats: false) { [weak self] _ in self?.closed("timeout", "connect") }
    }
    func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) { guard p === dev else { return }; p.discoverServices(nil) }
    func centralManager(_ c: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) { if p === dev { closed("gone", "\(String(describing: error))") } }
    func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) { if p === dev { closed("gone", "\(String(describing: error))") } }
    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        guard p === dev else { return }
        let s = p.services ?? []; waiting = s.count
        if s.isEmpty { return closed("noserial", "no services") }
        s.forEach { p.discoverCharacteristics(nil, for: $0) }
    }
    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        guard p === dev else { return }
        waiting -= 1; if waiting > 0 { return }
        let all = (p.services ?? []).map { ($0, $0.characteristics ?? []) }
        send?("log", ["text": all.map { "\($0.0.uuid.uuidString): " + $0.1.map { "\($0.uuid.uuidString)/\($0.properties.rawValue)" }.joined(separator: " ") }.joined(separator: " | ")])
        let canW: (CBCharacteristic) -> Bool = { $0.properties.contains(.write) || $0.properties.contains(.writeWithoutResponse) }
        let canN: (CBCharacteristic) -> Bool = { $0.properties.contains(.notify) || $0.properties.contains(.indicate) }
        for k in known {
            guard let (_, cs) = all.first(where: { $0.0.uuid == CBUUID(string: k.0) }) else { continue }
            if let r = cs.first(where: { $0.uuid == CBUUID(string: k.1) && canN($0) }), let w = cs.first(where: { $0.uuid == CBUUID(string: k.2) && canW($0) }) { rx = r; tx = w; break }
        }
        if tx == nil { // قطعة غير معروفة: أي خدمة خاصة فيها إرسال واستقبال (نتجنب خدمات النظام)
            let skip = ["1800", "1801", "180A", "180F"]
            for (s, cs) in all where !skip.contains(s.uuid.uuidString) { if let r = cs.first(where: canN), let w = cs.first(where: canW) { rx = r; tx = w; break } }
        }
        guard let r = rx, tx != nil else { return closed("noserial", "no pair") }
        p.setNotifyValue(true, for: r)
    }
    func peripheral(_ p: CBPeripheral, didUpdateNotificationStateFor c: CBCharacteristic, error: Error?) {
        guard p === dev, c.uuid == rx?.uuid, !opened else { return }
        if let e = error { return closed("noserial", "\(e)") }
        timer?.invalidate(); opened = true; send?("open", [:])
    }
    func peripheral(_ p: CBPeripheral, didUpdateValueFor c: CBCharacteristic, error: Error?) {
        guard p === dev, c.uuid == rx?.uuid, let d = c.value else { return }
        send?("rx", ["t": String(decoding: d, as: UTF8.self)])
    }
    func peripheralIsReady(toSendWriteWithoutResponse p: CBPeripheral) { pump() }
    func peripheral(_ p: CBPeripheral, didWriteValueFor c: CBCharacteristic, error: Error?) { if let e = error { send?("log", ["text": "write \(e)"]) }; pump() }
    private var acked: Bool { !(tx?.properties.contains(.writeWithoutResponse) ?? false) }
    private func pump(first: Bool = false) {
        guard let p = dev, let t = tx else { return }
        if acked { if !out.isEmpty { p.writeValue(out.removeFirst(), for: t, type: .withResponse) }; return }
        while !out.isEmpty, p.canSendWriteWithoutResponse { p.writeValue(out.removeFirst(), for: t, type: .withoutResponse) }
    }

    // MARK: واي فاي
    func connect(host: String, port: Int) {
        close(); stopScan()
        guard let p = NWEndpoint.Port(rawValue: UInt16(clamping: port)) else { return closed("wifi", "port") }
        let q = NWParameters.tcp; q.requiredInterfaceType = .wifi; q.prohibitExpensivePaths = false
        if let o = q.defaultProtocolStack.transportProtocol as? NWProtocolTCP.Options { o.noDelay = true; o.connectionTimeout = 10 }
        #if targetEnvironment(simulator)
        q.requiredInterfaceType = .loopback
        #endif
        let c = NWConnection(host: NWEndpoint.Host(host), port: p, using: q); tcp = c
        c.stateUpdateHandler = { [weak self, weak c] s in
            guard let self = self, let c = c, self.tcp === c else { return }
            switch s {
            case .ready: self.timer?.invalidate(); self.opened = true; self.send?("open", [:]); self.read(c)
            case .failed(let e): self.closed(self.opened ? "gone" : "wifi", "\(e)")
            case .waiting(let e): self.send?("log", ["text": "tcp waiting \(e)"])
            default: break
            }
        }
        c.start(queue: .main)
        timer = Timer.scheduledTimer(withTimeInterval: 14, repeats: false) { [weak self] _ in self?.closed("wifi", "timeout") }
    }
    private func read(_ c: NWConnection) {
        c.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [weak self] d, _, end, e in
            guard let self = self, self.tcp === c else { return }
            if let d = d, !d.isEmpty { self.send?("rx", ["t": String(decoding: d, as: UTF8.self)]) }
            if end || e != nil { return self.closed("gone", "\(String(describing: e))") }
            self.read(c)
        }
    }

    // MARK: مشترك
    func write(_ s: String) {
        let d = Data(s.utf8)
        if let c = tcp { c.send(content: d, completion: .contentProcessed { [weak self] e in if let e = e { self?.closed("gone", "\(e)") } }); return }
        guard let p = dev, let t = tx else { return }
        let n = max(20, min(180, p.maximumWriteValueLength(for: acked ? .withResponse : .withoutResponse))), idle = out.isEmpty
        var i = 0; while i < d.count { out.append(d.subdata(in: i..<min(i + n, d.count))); i += n }
        _ = t; if idle || !acked { pump() }
    }
    func close() {
        timer?.invalidate(); timer = nil; opened = false; out = []; tx = nil; rx = nil
        if let p = dev { dev = nil; central?.cancelPeripheralConnection(p) }
        if let c = tcp { tcp = nil; c.cancel() }
    }
    private func closed(_ why: String, _ text: String) { close(); send?("closed", ["why": why, "text": text]) }
}
