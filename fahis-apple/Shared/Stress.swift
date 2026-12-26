import Foundation
import Metal

/// اختبار الضغط: معالج ورسوميات، وسرعة القرص، وسلامة الذاكرة
final class Stress {
    static let shared = Stress()
    typealias Reply = ([String: Any]) -> Void
    private let lock = NSLock(); private var running = false, cpu = 0.0, gpu = 0.0
    private var on: Bool { lock.lock(); defer { lock.unlock() }; return running }
    func stop() { lock.lock(); running = false; lock.unlock() }
    private func begin() -> Bool { lock.lock(); defer { lock.unlock() }; if running { return false }; running = true; cpu = 0; gpu = 0; return true }

    func heat(_ secs: Double, _ reply: @escaping Reply) {
        guard begin() else { return reply(["err": "busy"]) }
        let group = DispatchGroup()
        for _ in 0..<ProcessInfo.processInfo.activeProcessorCount {
            let t = Thread { while self.on { let n = FHBurn(0.2); self.lock.lock(); self.cpu += n; self.lock.unlock() }; group.leave() }
            t.qualityOfService = .userInitiated; group.enter(); t.start()
        }
        let hasGPU = burnGPU(group), t0 = Date()
        DispatchQueue.global(qos: .userInteractive).async {
            var last = Date(), why = "time"; _ = Readings.now()
            while self.on {
                Thread.sleep(forTimeInterval: 1)
                let now = Date(), dt = now.timeIntervalSince(last); last = now
                self.lock.lock(); let c = self.cpu / dt, g = self.gpu / dt; self.cpu = 0; self.gpu = 0; self.lock.unlock()
                let l = Readings.now(), el = now.timeIntervalSince(t0)
                reply(["s": el, "total": secs, "cpu": c, "gpu": hasGPU ? g : -1, "live": l])
                let bat = ((l["bat"] as? [String: Any])?["temp"] as? Double) ?? 0
                if bat > 50 { why = "battery"; self.stop() } // حماية البطارية
                if ProcessInfo.processInfo.thermalState == .critical { why = "critical"; self.stop() }
                if el >= secs { self.stop() } else if !self.on && why == "time" { why = "user" }
            }
            group.wait(); reply(["done": true, "why": why])
        }
    }
    private func burnGPU(_ group: DispatchGroup) -> Bool {
        let src = "#include <metal_stdlib>\nusing namespace metal;\nkernel void burn(device float *b [[buffer(0)]], uint i [[thread_position_in_grid]]){float x=b[i]+0.5;for(int k=0;k<600;k++){x=sin(x)*1.7+cos(x*1.3);}b[i]=x;}"
        guard let d = MTLCreateSystemDefaultDevice(), let q = d.makeCommandQueue(), let f = (try? d.makeLibrary(source: src, options: nil))?.makeFunction(name: "burn"),
              let p = try? d.makeComputePipelineState(function: f), let b = d.makeBuffer(length: 4 << 20, options: .storageModePrivate) else { return false }
        let uneven = Readings.phone ? d.supportsFamily(.apple4) : true
        group.enter()
        let t = Thread {
            while self.on { autoreleasepool {
                guard let c = q.makeCommandBuffer(), let e = c.makeComputeCommandEncoder() else { Thread.sleep(forTimeInterval: 0.1); return }
                e.setComputePipelineState(p); e.setBuffer(b, offset: 0, index: 0)
                if !uneven { e.dispatchThreadgroups(MTLSize(width: (1 << 20) / 256, height: 1, depth: 1), threadsPerThreadgroup: MTLSize(width: 256, height: 1, depth: 1)) }
                else { e.dispatchThreads(MTLSize(width: 1 << 20, height: 1, depth: 1), threadsPerThreadgroup: MTLSize(width: min(p.maxTotalThreadsPerThreadgroup, 256), height: 1, depth: 1)) }
                e.endEncoding(); c.commit(); c.waitUntilCompleted()
                self.lock.lock(); self.gpu += 1; self.lock.unlock()
            } }
            group.leave()
        }
        t.start(); return true
    }

    func disk(_ reply: @escaping Reply) {
        DispatchQueue.global(qos: .userInitiated).async {
            let u = FileManager.default.temporaryDirectory.appendingPathComponent("fahis-speed.bin")
            let free = (try? u.deletingLastPathComponent().resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage) ?? 0
            guard free > (Readings.phone ? 2_000_000_000 : 6_000_000_000) else { return reply(["done": true, "err": "space"]) }
            let chunk = 8 << 20, count = Readings.phone ? 64 : 256 // نصف جيجا للآيفون، و2 جيجا للماك
            var raw: UnsafeMutableRawPointer?; guard posix_memalign(&raw, 16384, chunk) == 0, let p = raw else { return reply(["done": true, "err": "mem"]) }
            defer { free_(p); unlink(u.path) }
            arc4random_buf(p, chunk)
            func pass(_ write: Bool) -> Double? {
                let fd = open(u.path, write ? O_CREAT | O_TRUNC | O_WRONLY : O_RDONLY, 0o600); guard fd >= 0 else { return nil }; defer { close(fd) }
                _ = fcntl(fd, F_NOCACHE, 1); let t = Date()
                for i in 0..<count {
                    let n = write ? Darwin.write(fd, p, chunk) : Darwin.read(fd, p, chunk); if n != chunk { return nil }
                    if i % 32 == 0 { reply(["p": (write ? 0.0 : 0.5) + Double(i) / Double(count) / 2]) }
                }
                if write { _ = fcntl(fd, F_FULLFSYNC) }
                return Double(chunk) * Double(count) / 1e6 / Date().timeIntervalSince(t)
            }
            guard let w = pass(true), let r = pass(false) else { return reply(["done": true, "err": "io"]) }
            reply(["done": true, "write": w.rounded(), "read": r.rounded()])
        }
    }
    func memory(_ reply: @escaping Reply) {
        guard begin() else { return reply(["err": "busy"]) }
        DispatchQueue.global(qos: .userInitiated).async {
            var s = vm_statistics64(), n = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
            _ = withUnsafeMutablePointer(to: &s) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &n) } }
            let avail = Double(s.free_count + s.inactive_count + s.speculative_count) * Double(vm_kernel_page_size)
            let block = (Readings.phone ? 32 : 128) << 20, blocks = max(4, min(Readings.phone ? 16 : 256, Int(avail * 0.6) / block)) // الآيفون يغلق التطبيق إن أخذ أكثر
            var ptrs: [UnsafeMutableRawPointer] = [], bad: UInt64 = 0, tested = 0
            for i in 0..<blocks {
                if !self.on { break }
                guard let p = mmap(nil, block, PROT_READ | PROT_WRITE, MAP_ANON | MAP_PRIVATE, -1, 0), p != MAP_FAILED else { break }
                ptrs.append(p); let w = p.bindMemory(to: UInt64.self, capacity: block / 8)
                for seed in [UInt64(0xAAAAAAAAAAAAAAAA), 0x0123456789ABCDEF] { bad += FHMemPass(w, block / 8, seed ^ UInt64(i)) }
                tested += block; reply(["p": Double(i + 1) / Double(blocks)])
            }
            ptrs.forEach { munmap($0, block) }; let ok = self.on; self.stop()
            reply(["done": true, "gb": Double(tested) / 1_073_741_824, "bad": Double(bad), "user": !ok])
        }
    }
}
private func free_(_ p: UnsafeMutableRawPointer) { free(p) }
