import AVFoundation
import CoreMotion
import LocalAuthentication
import UIKit

enum Readings { static let phone = true; static func now() -> [String: Any] { SelfProbe.live() } }

/// ما يسمح النظام للتطبيق بقراءته عن الجهاز نفسه
enum SelfProbe {
    static func machine() -> String {
        if let s = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] { return s }
        var u = utsname(); uname(&u); return withUnsafeBytes(of: &u.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }
    static func cameras() -> [(AVCaptureDevice, String)] {
        let t: [AVCaptureDevice.DeviceType] = [.builtInWideAngleCamera, .builtInUltraWideCamera, .builtInTelephotoCamera, .builtInTrueDepthCamera]
        let all = AVCaptureDevice.DiscoverySession(deviceTypes: t, mediaType: .video, position: .unspecified).devices
        let trueDepth = all.contains { $0.deviceType == .builtInTrueDepthCamera }
        return all.filter { !(trueDepth && $0.position == .front && $0.deviceType == .builtInWideAngleCamera) }.map { d in
            (d, d.position == .front ? "الأمامية" : d.deviceType == .builtInUltraWideCamera ? "الواسعة جداً" : d.deviceType == .builtInTelephotoCamera ? "المقرّبة" : "الأساسية") }
    }
    static func uptime() -> Double {
        var t = timeval(), n = MemoryLayout<timeval>.size; guard sysctlbyname("kern.boottime", &t, &n, nil, 0) == 0 else { return ProcessInfo.processInfo.systemUptime }
        return Date().timeIntervalSince1970 - Double(t.tv_sec)
    }
    static func disk() -> (Double, Double) {
        let a = try? FileManager.default.attributesOfFileSystem(forPath: NSHomeDirectory())
        let free = (try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage).map(Double.init)
        return ((a?[.systemSize] as? NSNumber)?.doubleValue ?? 0, free ?? (a?[.systemFreeSize] as? NSNumber)?.doubleValue ?? 0)
    }
    /// يُستدعى من الخيط الرئيسي
    static func scan() -> [String: Any] {
        UIDevice.current.isBatteryMonitoringEnabled = true
        let d = disk(), s = UIScreen.main, m = CMMotionManager(), la = LAContext(); var e: NSError?
        let ok = la.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &e)
        var r: [String: Any] = ["at": Date().timeIntervalSince1970, "id": machine(), "phone": UIDevice.current.userInterfaceIdiom == .phone, "os": UIDevice.current.systemVersion,
            "mem": Double(ProcessInfo.processInfo.physicalMemory), "cores": ProcessInfo.processInfo.processorCount, "disk": d.0, "free": d.1, "up": uptime(), "uid": UIDevice.current.identifierForVendor?.uuidString ?? "",
            "w": s.nativeBounds.width, "h": s.nativeBounds.height, "scale": s.nativeScale, "hz": s.maximumFramesPerSecond, "thermal": ProcessInfo.processInfo.thermalState.rawValue,
            "cams": cameras().map { ["back": $0.0.position == .back, "n": $0.1] }, "bio": ["type": la.biometryType.rawValue, "ok": ok, "code": e?.code ?? 0],
            "sens": ["acc": m.isAccelerometerAvailable, "gyro": m.isGyroAvailable, "mag": m.isMagnetometerAvailable, "baro": CMAltimeter.isRelativeAltitudeAvailable()],
            "jail": ["/Applications/Cydia.app", "/Applications/Sileo.app", "/var/jb", "/usr/sbin/sshd"].contains { FileManager.default.fileExists(atPath: $0) }]
        #if targetEnvironment(simulator)
        r["sim"] = true; r["jail"] = false
        #endif
        let p = UIDevice.current.batteryLevel; if p >= 0 { r["pct"] = Double((p * 100).rounded()) }
        return r
    }

    private static var prev: [[UInt32]] = []; private static let lock = NSLock()
    private static func cores() -> [Double] {
        var count: natural_t = 0, info: processor_info_array_t?, n: mach_msg_type_number_t = 0
        guard host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &count, &info, &n) == KERN_SUCCESS, let p = info else { return [] }
        defer { vm_deallocate(mach_task_self_, vm_address_t(bitPattern: p), vm_size_t(Int(n) * MemoryLayout<integer_t>.stride)) }
        let now = (0..<Int(count)).map { c in (0..<4).map { UInt32(bitPattern: p[c * 4 + $0]) } }; defer { prev = now }
        guard prev.count == now.count else { return now.map { _ in 0 } }
        return zip(now, prev).map { a, b in let d = zip(a, b).map { Double($0 &- $1) }, s = d.reduce(0, +); return s > 0 ? (s - d[2]) / s * 100 : 0 }
    }
    static func live() -> [String: Any] {
        lock.lock(); defer { lock.unlock() }
        var o: [String: Any] = ["t": Date().timeIntervalSince1970, "up": uptime(), "thermal": ProcessInfo.processInfo.thermalState.rawValue, "cores": cores(), "temps": [], "fans": [], "low": ProcessInfo.processInfo.isLowPowerModeEnabled]
        var s = vm_statistics64(), n = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let r = withUnsafeMutablePointer(to: &s) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &n) } }
        if r == KERN_SUCCESS { o["memUsed"] = (Double(s.internal_page_count) - Double(s.purgeable_count) + Double(s.wire_count) + Double(s.compressor_page_count)) * Double(vm_kernel_page_size) }
        o["memTotal"] = Double(ProcessInfo.processInfo.physicalMemory); let d = disk(); o["free"] = d.1; o["disk"] = d.0
        let b: () -> [String: Any] = { let u = UIDevice.current; u.isBatteryMonitoringEnabled = true
            var x: [String: Any] = ["ac": u.batteryState == .charging || u.batteryState == .full, "chg": u.batteryState == .charging, "full": u.batteryState == .full]
            if u.batteryLevel >= 0 { x["pct"] = Double((u.batteryLevel * 100).rounded()) }; return x }
        o["bat"] = Thread.isMainThread ? b() : DispatchQueue.main.sync(execute: b)
        return o
    }
}
