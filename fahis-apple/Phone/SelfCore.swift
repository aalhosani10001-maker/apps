import AudioToolbox
import AVFoundation
import CoreBluetooth
import CoreLocation
import CoreMotion
import CoreTelephony
import LocalAuthentication
import Network
import UIKit

/// أوامر فحص الجهاز نفسه: نفس شكل أوامر الماك (cmd + rid)
final class SelfCore: NSObject, CBCentralManagerDelegate, CLLocationManagerDelegate {
    static let shared = SelfCore(); typealias Reply = ([String: Any]) -> Void
    weak var host: UIViewController?
    private var timers: [Timer] = [], tokens: [NSObjectProtocol] = [], motion: CMMotionManager?, bt: CBCentralManager?, loc: CLLocationManager?, path: NWPathMonitor?, net: Reply?, near = Set<UUID>()

    func handle(_ m: [String: Any], _ send: @escaping Reply) {
        guard let cmd = m["cmd"] as? String else { return }; let rid = m["rid"] ?? 0
        let r: Reply = { d in var d = d; d["rid"] = rid; send(d) }, i = (m["i"] as? NSNumber)?.intValue ?? 0
        switch cmd {
        case "scan": r(["done": true, "raw": SelfProbe.scan()])
        case "live": every(1.5) { r(["live": SelfProbe.live()]) }
        case "screen": show(ColorsVC(), r)
        case "panel": show(TouchVC(), r)
        case "cams": AVCaptureDevice.requestAccess(for: .video) { ok in DispatchQueue.main.async { if !ok { r(["err": "denied"]) } else if SelfProbe.cameras().isEmpty { r(["err": "none"]) } else { self.show(CamsVC(), r) } } }
        case "torch": r(["ok": torch(m["on"] as? Bool ?? false)])
        case "tone": SelfSound.shared.tone(m["side"] as? String ?? "spk", r)
        case "measure": SelfSound.shared.measure(r)
        case "micLevel": SelfSound.shared.level(i, r)
        case "micRecord": SelfSound.shared.record(i, r)
        case "vib": AudioServicesPlaySystemSound(kSystemSoundID_Vibrate); UINotificationFeedbackGenerator().notificationOccurred(.success); r(["ok": true])
        case "face": face(r)
        case "buttons": SelfSound.shared.buttons(r); watch(UIApplication.willResignActiveNotification) { r(["away": true]) }; watch(UIApplication.didBecomeActiveNotification) { r(["back": true]) }
        case "motion": sensors(r)
        case "prox": UIDevice.current.isProximityMonitoringEnabled = true; r(["have": UIDevice.current.isProximityMonitoringEnabled]); watch(UIDevice.proximityStateDidChangeNotification) { r(["near": UIDevice.current.proximityState]) }
        case "charge": UIDevice.current.isBatteryMonitoringEnabled = true; let f = { r(["state": UIDevice.current.batteryState.rawValue, "pct": Double((UIDevice.current.batteryLevel * 100).rounded())]) }; f(); watch(UIDevice.batteryStateDidChangeNotification, f)
        case "net": network(r)
        case "heat": Stress.shared.heat(min(900, max(5, (m["secs"] as? NSNumber)?.doubleValue ?? 120)), r)
        case "disk": Stress.shared.disk(r)
        case "memory": Stress.shared.memory(r)
        case "stop": stop()
        default: break
        }
    }
    func stop() {
        timers.forEach { $0.invalidate() }; timers = []; tokens.forEach(NotificationCenter.default.removeObserver); tokens = []; Stress.shared.stop(); SelfSound.shared.stop(); _ = torch(false)
        motion?.stopDeviceMotionUpdates(); motion?.stopMagnetometerUpdates(); motion = nil; UIDevice.current.isProximityMonitoringEnabled = false; bt?.delegate = nil; if bt?.state == .poweredOn { bt?.stopScan() }; bt = nil; loc?.stopUpdatingLocation(); loc = nil; path?.cancel(); path = nil; net = nil; near = []
    }
    private func every(_ s: Double, _ f: @escaping () -> Void) { f(); timers.append(Timer.scheduledTimer(withTimeInterval: s, repeats: true) { _ in f() }) }
    private func watch(_ n: Notification.Name, _ f: @escaping () -> Void) { tokens.append(NotificationCenter.default.addObserver(forName: n, object: nil, queue: .main) { _ in f() }) }
    private func show(_ v: FullVC, _ r: @escaping Reply) { v.done = r; host?.present(v, animated: false) }
    private func torch(_ on: Bool) -> Bool {
        guard let d = AVCaptureDevice.default(for: .video), d.hasTorch, (try? d.lockForConfiguration()) != nil else { return false }; defer { d.unlockForConfiguration() }
        if on { return (try? d.setTorchModeOn(level: 1)) != nil }; d.torchMode = .off; return true
    }
    private func face(_ r: @escaping Reply) {
        let c = LAContext(); var e: NSError?; c.localizedFallbackTitle = ""
        guard c.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &e) else { return r(["done": true, "ok": false, "code": e?.code ?? 0]) }
        c.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "تجربة الوجه أو البصمة") { ok, e in r(["done": true, "ok": ok, "code": (e as NSError?)?.code ?? 0]) }
    }
    private func sensors(_ r: @escaping Reply) {
        let m = CMMotionManager(); motion = m; m.deviceMotionUpdateInterval = 0.1; m.magnetometerUpdateInterval = 0.1; if m.isMagnetometerAvailable { m.startMagnetometerUpdates() }
        guard m.isDeviceMotionAvailable else { return r(["err": "none"]) }; m.startDeviceMotionUpdates()
        every(0.12) { guard let d = m.deviceMotion else { return }; let a = d.userAcceleration, g = d.rotationRate, f = m.magnetometerData?.magneticField
            r(["x": d.gravity.x, "y": d.gravity.y, "shake": sqrt(a.x * a.x + a.y * a.y + a.z * a.z), "rot": sqrt(g.x * g.x + g.y * g.y + g.z * g.z), "mag": f.map { sqrt($0.x * $0.x + $0.y * $0.y + $0.z * $0.z) } ?? 0]) }
    }
    private func network(_ r: @escaping Reply) {
        net = r; let p = NWPathMonitor(); path = p
        p.pathUpdateHandler = { x in r(["wifi": x.usesInterfaceType(.wifi), "cell": x.usesInterfaceType(.cellular), "online": x.status == .satisfied]) }; p.start(queue: .main)
        let t = CTTelephonyNetworkInfo().serviceCurrentRadioAccessTechnology?.values.first ?? ""
        r(["radio": t.contains("NR") ? "الجيل الخامس" : t.contains("LTE") ? "الجيل الرابع" : t.isEmpty ? "" : "الجيل الثالث أو أقدم"])
        bt = CBCentralManager(delegate: self, queue: .main); let l = CLLocationManager(); loc = l; l.delegate = self; l.desiredAccuracy = kCLLocationAccuracyBest; l.requestWhenInUseAuthorization(); l.startUpdatingLocation()
    }
    func centralManagerDidUpdateState(_ c: CBCentralManager) { net?(["bt": c.state.rawValue]); if c.state == .poweredOn { c.scanForPeripherals(withServices: nil) } }
    func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral, advertisementData: [String: Any], rssi: NSNumber) { if near.insert(p.identifier).inserted { net?(["bt": 5, "near": near.count]) } }
    func locationManager(_ m: CLLocationManager, didUpdateLocations l: [CLLocation]) { if let a = l.last?.horizontalAccuracy, a >= 0 { net?(["gps": a.rounded()]) } }
    func locationManager(_ m: CLLocationManager, didFailWithError e: Error) { if (e as? CLError)?.code == .denied { net?(["gps": -1]) } }
}
