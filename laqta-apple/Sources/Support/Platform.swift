import SwiftUI
import AVFoundation
import Photos
import UniformTypeIdentifiers
#if os(iOS)
import UIKit
#else
import AppKit
#endif

enum Platform {
    /// اختيار عدة ملفات مرة واحدة (على الجوال: المس الملفات ثم زر الفتح أو علامة الصح بالأعلى)
    static var multiFilePick: Bool { true }

    /// تلميح يظهر قبل فتح نافذة الملفات على الجوال
    static var filesHint: String {
        #if os(macOS)
        return ""
        #else
        return "في الملفات: المس الفيديوهات لتحديدها (تظهر عليها علامة صح)، ثم اضغط زر الفتح أو علامة الصح ✓ بالأعلى."
        #endif
    }

    /// زر الأوامر مضغوط الآن (الماك) لإضافة عناصر إلى التحديد
    static var commandHeld: Bool {
        #if os(macOS)
        return NSEvent.modifierFlags.contains(.command) || NSEvent.modifierFlags.contains(.shift)
        #else
        return false
        #endif
    }

    static func keepAwake(_ on: Bool) {
        #if os(iOS)
        DispatchQueue.main.async { UIApplication.shared.isIdleTimerDisabled = on }
        #endif
    }

    static func copy(_ s: String) {
        #if os(iOS)
        UIPasteboard.general.string = s
        #else
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(s, forType: .string)
        #endif
    }

    static var deviceInfo: String {
        let os = ProcessInfo.processInfo.operatingSystemVersionString
        #if os(iOS)
        return "آيفون/آيباد — النظام \(os)"
        #else
        return "ماك — النظام \(os)"
        #endif
    }

    static var isMac: Bool {
        #if os(macOS)
        return true
        #else
        return false
        #endif
    }

    /// حفظ الفيديو في الصور
    static func saveToPhotos(_ url: URL) async -> Bool {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { return false }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                _ = PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
            }
            return true
        } catch {
            Diag.shared.log("فشل الحفظ في الصور: \(error)")
            return false
        }
    }

    #if os(macOS)
    /// نافذة «حفظ باسم» على الماك
    @MainActor
    static func saveWithPanel(_ url: URL) -> URL? {
        let p = NSSavePanel()
        p.nameFieldStringValue = url.lastPathComponent
        p.allowedContentTypes = [.mpeg4Movie]
        p.directoryURL = FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask).first
        guard p.runModal() == .OK, let dst = p.url else { return nil }
        try? FileManager.default.removeItem(at: dst)
        do { try FileManager.default.copyItem(at: url, to: dst) } catch { return nil }
        NSWorkspace.shared.activateFileViewerSelecting([dst])
        return dst
    }
    #endif
}

// MARK: - سطح عرض المشغّل

#if os(iOS)
final class PlayerUIView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}

struct PlayerSurface: UIViewRepresentable {
    let player: AVPlayer
    func makeUIView(context: Context) -> PlayerUIView {
        let v = PlayerUIView()
        v.backgroundColor = .black
        v.playerLayer.videoGravity = .resizeAspect
        v.playerLayer.player = player
        return v
    }
    func updateUIView(_ v: PlayerUIView, context: Context) {
        if v.playerLayer.player !== player { v.playerLayer.player = player }
    }
}
#else
final class PlayerNSView: NSView {
    let playerLayer = AVPlayerLayer()
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        playerLayer.videoGravity = .resizeAspect
        layer?.addSublayer(playerLayer)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        playerLayer.frame = bounds
        CATransaction.commit()
    }
}

struct PlayerSurface: NSViewRepresentable {
    let player: AVPlayer
    func makeNSView(context: Context) -> PlayerNSView {
        let v = PlayerNSView()
        v.playerLayer.player = player
        return v
    }
    func updateNSView(_ v: PlayerNSView, context: Context) {
        if v.playerLayer.player !== player { v.playerLayer.player = player }
    }
}
#endif
