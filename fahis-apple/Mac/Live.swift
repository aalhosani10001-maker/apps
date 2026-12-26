import Foundation
import IOKit

/// القراءات المباشرة: المعالج والذاكرة والحرارة والمراوح والبطارية
final class Live {
    static let shared = Live()
    private var prev: [[UInt32]] = []
    private let lock = NSLock()
    private lazy var smcKeys: [String] = FHSmcTempKeys()
    private lazy var arm: Bool = { var v: Int32 = 0, n = MemoryLayout<Int32>.size; sysctlbyname("hw.optional.arm64", &v, &n, nil, 0); return v == 1 }()

    static func sysctl(_ k: String) -> String {
        var n = 0; sysctlbyname(k, nil, &n, nil, 0); guard n > 0 else { return "" }
        var b = [CChar](repeating: 0, count: n + 1); sysctlbyname(k, &b, &n, nil, 0); return String(cString: b)
    }
    static func uptime() -> Double {
        var t = timeval(), n = MemoryLayout<timeval>.size; guard sysctlbyname("kern.boottime", &t, &n, nil, 0) == 0 else { return 0 }
        return Date().timeIntervalSince1970 - Double(t.tv_sec)
    }

    func read() -> [String: Any] {
        lock.lock(); defer { lock.unlock() }
        var o: [String: Any] = ["t": Date().timeIntervalSince1970, "up": Live.uptime(), "thermal": ProcessInfo.processInfo.thermalState.rawValue]
        o["cores"] = cores(); memory(&o); o["temps"] = temps(); o["fans"] = fans()
        if let g = Probe.services("IOAccelerator").compactMap({ ($0.props["PerformanceStatistics"] as? [String: Any])?["Device Utilization %"] as? NSNumber }).map({ $0.doubleValue }).max() { o["gpu"] = g }
        if let w = FHSmc("PSTR")?.doubleValue, w > 0, w < 400 { o["watts"] = w }
        if let b = Probe.battery() {
            func n(_ k: String) -> Double? { (b[k] as? NSNumber).map { Double($0.int64Value) } }
            var d: [String: Any] = ["ac": (b["ExternalConnected"] as? Bool) ?? false, "chg": (b["IsCharging"] as? Bool) ?? false, "full": (b["FullyCharged"] as? Bool) ?? false]
            if let c = n("AppleRawCurrentCapacity"), let m = n("AppleRawMaxCapacity"), m > 0 { d["raw"] = c; d["rawMax"] = m }
            if let c = n("CurrentCapacity"), let m = n("MaxCapacity"), m > 0 { d["pct"] = c / m * 100 }
            if let v = n("Voltage") { d["v"] = v / 1000; if let a = n("InstantAmperage") ?? n("Amperage"), abs(a) < 20000 { d["a"] = a / 1000; d["w"] = v * a / 1e6 } }
            if let t = n("Temperature") { d["temp"] = t > 2000 ? t / 100 : t / 10 }
            if let t = n("TimeRemaining"), t > 0, t < 6000 { d["mins"] = t }
            if let a = b["AdapterDetails"] as? [String: Any], let w = a["Watts"] as? NSNumber { d["adapter"] = w }
            o["bat"] = d
        }
        return o
    }

    private func cores() -> [Double] {
        var count: natural_t = 0, info: processor_info_array_t?, n: mach_msg_type_number_t = 0
        guard host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &count, &info, &n) == KERN_SUCCESS, let p = info else { return [] }
        defer { vm_deallocate(mach_task_self_, vm_address_t(bitPattern: p), vm_size_t(Int(n) * MemoryLayout<integer_t>.stride)) }
        let now = (0..<Int(count)).map { c in (0..<4).map { UInt32(bitPattern: p[c * 4 + $0]) } }
        defer { prev = now }
        guard prev.count == now.count else { return now.map { _ in 0 } }
        return zip(now, prev).map { a, b in
            let d = zip(a, b).map { Double($0 &- $1) }, sum = d.reduce(0, +) // مستخدم، نظام، خامل، مخفض
            return sum > 0 ? (sum - d[2]) / sum * 100 : 0
        }
    }
    private func memory(_ o: inout [String: Any]) {
        var s = vm_statistics64(), n = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let r = withUnsafeMutablePointer(to: &s) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &n) } }
        guard r == KERN_SUCCESS else { return }
        let page = Double(vm_kernel_page_size)
        o["memUsed"] = (Double(s.internal_page_count) - Double(s.purgeable_count) + Double(s.wire_count) + Double(s.compressor_page_count)) * page
        o["memTotal"] = Double(ProcessInfo.processInfo.physicalMemory)
        var x = xsw_usage(), m = MemoryLayout<xsw_usage>.size
        if sysctlbyname("vm.swapusage", &x, &m, nil, 0) == 0 { o["swap"] = Double(x.xsu_used) }
    }
    /// كل حساس مع مجموعته: cpu, gpu, bat, ssd, other
    private func temps() -> [[String: Any]] {
        var out: [[String: Any]] = []
        func add(_ n: String, _ g: String, _ v: Double) { if v >= 10 && v <= 125 { out.append(["n": n, "g": g, "v": (v * 10).rounded() / 10]) } }
        for k in smcKeys {
            guard let v = FHSmc(k)?.doubleValue else { continue }
            let two = String(k.prefix(2)); var g = "other"
            if arm { g = ["Tp": "cpu", "Te": "cpu", "Tf": "cpu", "Tg": "gpu", "TB": "bat", "TH": "ssd"][two] ?? "other" }
            else { g = ["TC": "cpu", "TG": "gpu", "TB": "bat", "TH": "ssd"][two] ?? "other" }
            add(k, g, v)
        }
        for t in FHHidTemps() {
            guard let n = t["n"] as? String, let v = (t["v"] as? NSNumber)?.doubleValue else { continue }
            let l = n.lowercased()
            let g = l.contains("battery") ? "bat" : l.contains("nand") ? "ssd" : l.contains("gpu") ? "gpu" : l.contains("tdie") || l.contains("acc mtr") || l.contains("soc mtr") ? "cpu" : "other"
            add(n, g, v)
        }
        return out
    }
    private func fans() -> [[String: Any]] {
        guard let n = FHSmc("FNum")?.intValue, n > 0, n < 10 else { return [] }
        return (0..<n).compactMap { i in
            guard let r = FHSmc("F\(i)Ac")?.doubleValue else { return nil }
            return ["rpm": r.rounded(), "min": FHSmc("F\(i)Mn")?.doubleValue ?? 0, "max": FHSmc("F\(i)Mx")?.doubleValue ?? 0]
        }
    }
}

enum Readings { static let phone = false; static func now() -> [String: Any] { Live.shared.read() } }
