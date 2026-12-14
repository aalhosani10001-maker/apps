import SwiftUI

#if os(macOS)
import AppKit

/// يلتقط عجلة الماوس ولوحة اللمس فوق الخط الزمني بدون أن يمنع النقر والسحب
struct ScrollWheelCatcher: NSViewRepresentable {
    var onScroll: (CGFloat, CGFloat, Bool) -> Void

    func makeNSView(context: Context) -> CatcherView {
        let v = CatcherView()
        v.onScroll = onScroll
        return v
    }

    func updateNSView(_ v: CatcherView, context: Context) { v.onScroll = onScroll }

    final class CatcherView: NSView {
        var onScroll: ((CGFloat, CGFloat, Bool) -> Void)?
        private var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let mo = monitor { NSEvent.removeMonitor(mo); monitor = nil }
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] e in
                guard let self, let w = self.window, e.window === w else { return e }
                let p = self.convert(e.locationInWindow, from: nil)
                guard self.bounds.contains(p) else { return e }
                let k: CGFloat = e.hasPreciseScrollingDeltas ? 1 : 12
                self.onScroll?(e.scrollingDeltaX * k, e.scrollingDeltaY * k, e.modifierFlags.contains(.command))
                return nil
            }
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func removeFromSuperview() {
            if let mo = monitor { NSEvent.removeMonitor(mo); monitor = nil }
            super.removeFromSuperview()
        }
    }
}
#else
struct ScrollWheelCatcher: View {
    var onScroll: (CGFloat, CGFloat, Bool) -> Void
    var body: some View { Color.clear }
}
#endif
