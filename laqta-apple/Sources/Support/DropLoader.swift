import SwiftUI
import UniformTypeIdentifiers

/// تحويل الملفات المسحوبة والمُفلتة (من فايندر أو الملفات أو الصور) إلى روابط ملفات
enum DropLoader {
    static let types: [UTType] = [.fileURL, .movie, .video, .image, .audio]

    /// copy = نسخة مؤقتة (للمحرر). بدونها يبقى الرابط الأصلي على الماك حتى تُحفظ النتائج بجانبه.
    static func urls(from providers: [NSItemProvider], copy: Bool = true) async -> [URL] {
        var out: [URL] = []
        for p in providers {
            if let u = await load(p, copy: copy) { out.append(u) }
        }
        Diag.shared.log("إفلات: \(providers.count) عناصر ← \(out.count) ملفات")
        return out
    }

    private static func load(_ p: NSItemProvider, copy: Bool) async -> URL? {
        // 1) رابط ملف (فايندر على الماك، وأغلب حالات الملفات)
        if p.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            let u: URL? = await withCheckedContinuation { c in
                _ = p.loadObject(ofClass: URL.self) { url, _ in
                    guard let url else { c.resume(returning: nil); return }
                    #if os(macOS)
                    if !copy { c.resume(returning: url); return }
                    #endif
                    c.resume(returning: tempCopy(url))
                }
            }
            if let u { return u }
        }
        // 2) تمثيل ملف (الصور وتطبيق الملفات على الآيفون والآيباد)
        for t in [UTType.movie, .video, .image, .audio] where p.hasItemConformingToTypeIdentifier(t.identifier) {
            let u: URL? = await withCheckedContinuation { c in
                _ = p.loadFileRepresentation(forTypeIdentifier: t.identifier) { url, _ in
                    c.resume(returning: url.flatMap(tempCopy))
                }
            }
            if let u { return u }
        }
        return nil
    }

    /// نسخة مؤقتة لأن الرابط لا يبقى صالحاً بعد الإفلات
    static func tempCopy(_ url: URL) -> URL? {
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("drop-" + UUID().uuidString)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let name = url.lastPathComponent.isEmpty ? "file.\(url.pathExtension)" : url.lastPathComponent
        let dst = dir.appendingPathComponent(name)
        return (try? FileManager.default.copyItem(at: url, to: dst)) != nil ? dst : nil
    }
}

/// منطقة إفلات تظهر بإطار ملوّن عند السحب فوقها
struct DropArea: ViewModifier {
    var copy = true
    let onURLs: ([URL]) -> Void
    @State private var targeted = false

    func body(content: Content) -> some View {
        content
            .onDrop(of: DropLoader.types, isTargeted: $targeted) { providers in
                Task { @MainActor in
                    let urls = await DropLoader.urls(from: providers, copy: copy)
                    if !urls.isEmpty { onURLs(urls) }
                }
                return true
            }
            .overlay {
                if targeted {
                    RoundedRectangle(cornerRadius: 16).stroke(Theme.accent, style: StrokeStyle(lineWidth: 3, dash: [10, 6]))
                        .background(Theme.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
                        .padding(4).allowsHitTesting(false)
                }
            }
    }
}

extension View {
    func dropFiles(copy: Bool = true, _ onURLs: @escaping ([URL]) -> Void) -> some View {
        modifier(DropArea(copy: copy, onURLs: onURLs))
    }
}
