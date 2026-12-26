import CoreWLAN
import Foundation
import IOKit
import LocalAuthentication

/// يجمع البيانات الخام من النظام، والتحليل كله في الواجهة (core.js)
enum Probe {
    static func run(_ path: String, _ args: [String], timeout: Double = 40) -> String? {
        let p = Process(); p.executableURL = URL(fileURLWithPath: path); p.arguments = args
        var env = ProcessInfo.processInfo.environment; env["LANG"] = "en_US.UTF-8"; p.environment = env
        let out = Pipe(); p.standardOutput = out; p.standardError = FileHandle.nullDevice; p.standardInput = FileHandle.nullDevice
        do { try p.run() } catch { return nil }
        let kill = DispatchWorkItem { if p.isRunning { p.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: kill)
        let d = out.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit(); kill.cancel()
        return p.terminationReason == .uncaughtSignal ? nil : String(decoding: d, as: UTF8.self)
    }

    /// يحوّل قيم سجل النظام إلى قيم تُرسل كنص
    static func clean(_ v: Any) -> Any {
        if let d = v as? Data { return "hex:" + d.prefix(512).map { String(format: "%02x", $0) }.joined() }
        if let a = v as? [Any] { return a.map(clean) }
        if let o = v as? [String: Any] { return o.mapValues(clean) }
        if let n = v as? NSNumber { return n.doubleValue.isFinite ? n : NSNull() }
        if let s = v as? String { return s }
        return "\(v)"
    }
    static func props(_ s: io_registry_entry_t) -> [String: Any]? {
        var p: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(s, &p, kCFAllocatorDefault, 0) == KERN_SUCCESS else { return nil }
        return p?.takeRetainedValue() as? [String: Any]
    }
    static func services(_ cls: String) -> [(name: String, props: [String: Any])] {
        var it: io_iterator_t = 0; var out: [(String, [String: Any])] = []
        guard IOServiceGetMatchingServices(0, IOServiceMatching(cls), &it) == KERN_SUCCESS else { return [] }
        while case let s = IOIteratorNext(it), s != 0 {
            var n = [CChar](repeating: 0, count: 128); IORegistryEntryGetName(s, &n)
            if let p = props(s) { out.append((String(cString: n), p)) }
            IOObjectRelease(s)
        }
        IOObjectRelease(it); return out
    }
    static func battery() -> [String: Any]? { services("AppleSmartBattery").first?.props }

    static func displays() -> [[String: Any]] {
        var out: [[String: Any]] = []
        for c in ["AppleCLCD2", "IOMobileFramebufferShim"] {
            for s in services(c) { if let a = s.props["DisplayAttributes"] { out.append(["attr": clean(a), "external": s.props["external"] as? Bool ?? false]) } }
        }
        for s in services("IODisplayConnect") + services("AppleBacklightDisplay") { if let e = s.props["IODisplayEDID"] { out.append(["edid": clean(e), "name": s.name]) } }
        return out
    }
    /// المنافذ وما هو موصول الآن
    static func ports() -> [String: Any] {
        let usb = services("IOUSBHostDevice").compactMap { s -> [String: Any]? in
            let p = s.props; if (p["Built-In"] as? Bool) == true { return nil }
            let loc = (p["locationID"] as? NSNumber)?.uint32Value ?? 0
            return ["name": p["USB Product Name"] as? String ?? s.name, "loc": String(format: "%08x", loc), "speed": (p["Device Speed"] as? NSNumber)?.intValue ?? -1]
        }
        let ports = services("IOPort").map { s -> [String: Any] in
            ["type": s.props["PortTypeDescription"] as? String ?? s.name, "no": (s.props["PortNumber"] as? NSNumber)?.intValue ?? 0, "on": (s.props["ConnectionActive"] as? Bool) ?? false]
        }
        let b = battery()
        return ["usb": usb, "ports": ports, "ac": (b?["ExternalConnected"] as? Bool) ?? false, "adapter": clean(b?["AdapterDetails"] ?? [:])]
    }
    static func wifi() -> [String: Any] {
        guard let i = CWWiFiClient.shared().interface() else { return ["none": true] }
        return ["on": i.powerOn(), "rssi": i.rssiValue(), "noise": i.noiseMeasurement(), "rate": i.transmitRate(), "band": i.wlanChannel()?.channelBand.rawValue ?? 0, "ch": i.wlanChannel()?.channelNumber ?? 0]
    }
    static func touchID() -> [String: Any] {
        let c = LAContext(); var e: NSError?; let ok = c.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &e)
        return ["type": c.biometryType.rawValue, "ok": ok, "code": e?.code ?? 0]
    }
    /// ملفات أعطال النظام الكاملة وأعطال البرامج
    static func crashes() -> [String: Any] {
        let fm = FileManager.default; var panics: [Double] = [], apps: [[String: Any]] = [], readable = false
        for dir in ["/Library/Logs/DiagnosticReports", NSHomeDirectory() + "/Library/Logs/DiagnosticReports"] {
            for sub in ["", "/Retired"] {
                guard let l = try? fm.contentsOfDirectory(atPath: dir + sub) else { continue }
                if dir.hasPrefix("/Library") && sub.isEmpty { readable = true }
                for f in l {
                    let t = ((try? fm.attributesOfItem(atPath: "\(dir)\(sub)/\(f)"))?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
                    if f.hasSuffix(".panic") || f.contains("panic-full") || f.hasPrefix("Kernel_") { panics.append(t) }
                    else if f.hasSuffix(".ips") || f.hasSuffix(".crash") { apps.append(["n": f.split(separator: "-").first.map(String.init) ?? f, "t": t]) }
                }
            }
        }
        return ["readable": readable, "panics": panics, "apps": Array(apps.suffix(200))]
    }

    static func scan(deep: Bool, step: @escaping (String) -> Void) -> [String: Any] {
        var r: [String: Any] = ["at": Date().timeIntervalSince1970]; let lock = NSLock(); let g = DispatchGroup()
        func put(_ k: String, _ label: String, _ f: @escaping () -> Any?) {
            g.enter()
            DispatchQueue.global(qos: .userInitiated).async {
                let v = f(); lock.lock(); r[k] = v ?? NSNull(); lock.unlock(); step(label); g.leave()
            }
        }
        func sp(_ types: [String]) -> Any? {
            guard let t = run("/usr/sbin/system_profiler", ["-json"] + types, timeout: 60) else { return nil }
            return try? JSONSerialization.jsonObject(with: Data(t.utf8))
        }
        put("hw", "معلومات الجهاز") { sp(["SPHardwareDataType", "SPSoftwareDataType"]) }
        put("power", "البطارية") { sp(["SPPowerDataType"]) }
        put("disp", "الشاشة") { sp(["SPDisplaysDataType"]) }
        put("disk", "القرص") { sp(["SPNVMeDataType", "SPSerialATADataType", "SPStorageDataType"]) }
        put("mem", "الذاكرة") { sp(["SPMemoryDataType"]) }
        put("io", "الكاميرا والصوت") { sp(["SPCameraDataType", "SPAudioDataType", "SPBluetoothDataType"]) }
        put("installs", "سجل التحديثات") { sp(["SPInstallHistoryDataType"]) }
        put("sip", "الحماية") { run("/usr/bin/csrutil", ["status"], timeout: 15) }
        put("vault", "الحماية") { run("/usr/bin/fdesetup", ["status"], timeout: 15) }
        put("mdm", "الإدارة عن بعد") { run("/usr/bin/profiles", ["status", "-type", "enrollment"], timeout: 20) }
        put("nvme", "صحة القرص") { FHNvme() }
        put("trueTone", "الشاشة") { FHTrueTone() }
        put("displays", "الشاشة") { displays() }
        put("crash", "سجل الأعطال") { crashes() }
        put("ports", "المنافذ") { ports() }
        put("wifi", "الشبكة") { wifi() }
        put("touch", "البصمة") { touchID() }
        put("battery", "البطارية") { battery().map(clean) }
        put("audioOut", "السماعات") { Sound.output() }
        put("product", "معلومات الجهاز") {
            let e = IORegistryEntryFromPath(0, "IODeviceTree:/product"); guard e != 0 else { return nil }; defer { IOObjectRelease(e) }
            return (props(e)?["product-description"] as? Data).map { String(decoding: $0.filter { $0 != 0 }, as: UTF8.self) }
        }
        put("sys", "معلومات الجهاز") {
            let setup = (try? FileManager.default.attributesOfItem(atPath: "/var/db/.AppleSetupDone"))?[.modificationDate] as? Date
            var arm: Int32 = 0, n = MemoryLayout<Int32>.size; sysctlbyname("hw.optional.arm64", &arm, &n, nil, 0)
            return ["model": Live.sysctl("hw.model"), "cpu": Live.sysctl("machdep.cpu.brand_string"), "arm": arm == 1, "mem": ProcessInfo.processInfo.physicalMemory,
                    "up": Live.uptime(), "setup": setup?.timeIntervalSince1970 ?? 0, "os": ProcessInfo.processInfo.operatingSystemVersionString] as [String: Any]
        }
        if deep {
            put("shutdowns", "أسباب الإطفاء السابقة") {
                run("/usr/bin/log", ["show", "--last", "14d", "--style", "compact", "--predicate", "process == \"kernel\" AND eventMessage CONTAINS \"shutdown cause\""], timeout: 90)
                    .map { $0.split(separator: "\n").filter { $0.contains("cause: ") }.suffix(60).joined(separator: "\n") }
            }
        }
        g.wait()
        r["live"] = Live.shared.read()
        return r
    }
}
