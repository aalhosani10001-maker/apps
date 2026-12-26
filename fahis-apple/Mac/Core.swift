import Foundation

/// أوامر الفحص: نفسها من نافذة الماك أو من الآيفون. كل رد يحمل رقم الطلب.
final class Core {
    static let shared = Core()
    typealias Reply = ([String: Any]) -> Void
    private var timers: [String: DispatchSourceTimer] = [:]
    private let q = DispatchQueue(label: "core")

    func handle(_ m: [String: Any], from who: String, _ send: @escaping Reply) {
        guard let cmd = m["cmd"] as? String else { return }
        let rid = m["rid"] ?? 0
        let r: Reply = { d in var d = d; d["rid"] = rid; send(d) }
        let main = { (f: @escaping () -> Void) in DispatchQueue.main.async(execute: f) }
        switch cmd {
        case "scan":
            let deep = m["deep"] as? Bool ?? true
            DispatchQueue.global(qos: .userInitiated).async {
                let raw = Probe.scan(deep: deep) { r(["step": $0]) }; r(["done": true, "raw": raw])
            }
        case "live": every(who + "live", 1.5) { r(["live": Live.shared.read()]) }
        case "ports": every(who + "ports", 1) { r(["ports": Probe.ports()]) }
        case "tone": main { Sound.shared.tone(m["side"] as? String ?? "B", sweep: m["sweep"] as? Bool ?? false, reply: r) }
        case "measure": main { Sound.shared.measure(r) }
        case "micLevel": main { Sound.shared.level(r) }
        case "micRecord": main { Sound.shared.record(r) }
        case "volume": main { r(["volume": Sound.volume() ?? -1]) }
        case "screen": main { TestWindows.shared.screen(r) }
        case "pad": main { TestWindows.shared.trackpad(r) }
        case "camera": main { TestWindows.shared.camera(r) }
        case "keys": main { TestWindows.shared.keys(true, r) }
        case "touch": main { Touch.verify(r) }
        case "heat": Stress.shared.heat(min(900, max(5, (m["secs"] as? NSNumber)?.doubleValue ?? 120)), r)
        case "disk": Stress.shared.disk(r)
        case "memory": Stress.shared.memory(r)
        case "stop": stop(who)
        default: break
        }
    }
    func stop(_ who: String) {
        q.sync { for k in timers.keys where k.hasPrefix(who) { timers[k]?.cancel(); timers[k] = nil } }
        Stress.shared.stop()
        DispatchQueue.main.async { Sound.shared.stop(); TestWindows.shared.keys(false, nil); TestWindows.shared.close() }
    }
    private func every(_ key: String, _ s: Double, _ f: @escaping () -> Void) {
        q.sync {
            timers[key]?.cancel(); let t = DispatchSource.makeTimerSource(queue: DispatchQueue(label: key))
            t.schedule(deadline: .now(), repeating: s); t.setEventHandler(handler: f); t.resume(); timers[key] = t
        }
    }
}
