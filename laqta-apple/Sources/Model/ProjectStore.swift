import Foundation
import AVFoundation
import ImageIO

enum StoreError: LocalizedError {
    case notVideo
    var errorDescription: String? { "الملف ليس فيديو صالحاً" }
}

/// حفظ المشاريع: كل مشروع مجلد فيه ملف المشروع ومجلد الوسائط.
@MainActor
final class ProjectStore: ObservableObject {
    @Published private(set) var projects: [Project] = []
    let root: URL

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        root = base.appendingPathComponent("Laqta/Projects", isDirectory: true)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        reload()
    }

    nonisolated func folder(_ id: UUID) -> URL { root.appendingPathComponent(id.uuidString, isDirectory: true) }
    nonisolated func mediaFolder(_ id: UUID) -> URL { folder(id).appendingPathComponent("media", isDirectory: true) }
    nonisolated func mediaURL(_ projectID: UUID, _ file: String) -> URL { mediaFolder(projectID).appendingPathComponent(file) }
    private func jsonURL(_ id: UUID) -> URL { folder(id).appendingPathComponent("project.json") }

    func project(_ id: UUID) -> Project? { projects.first { $0.id == id } }

    func reload() {
        let fm = FileManager.default
        let dirs = (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        let dec = JSONDecoder()
        var list: [Project] = []
        for d in dirs {
            let f = d.appendingPathComponent("project.json")
            guard let data = try? Data(contentsOf: f) else { continue }
            do { list.append(try dec.decode(Project.self, from: data)) }
            catch { Diag.shared.log("تعذر قراءة مشروع \(d.lastPathComponent): \(error)") }
        }
        projects = list.sorted { $0.modified > $1.modified }
    }

    func save(_ p: Project) {
        var p = p
        p.modified = Date()
        do {
            try FileManager.default.createDirectory(at: mediaFolder(p.id), withIntermediateDirectories: true)
            let enc = JSONEncoder()
            enc.outputFormatting = [.prettyPrinted]
            try enc.encode(p).write(to: jsonURL(p.id), options: .atomic)
        } catch {
            Diag.shared.log("فشل حفظ المشروع: \(error)")
        }
        if let i = projects.firstIndex(where: { $0.id == p.id }) {
            projects.remove(at: i)
        }
        projects.insert(p, at: 0)
    }

    func create(name: String? = nil) -> Project {
        let df = DateFormatter()
        df.locale = Locale(identifier: "ar@numbers=latn")
        df.dateFormat = "d MMMM - h:mm a"
        let p = Project(name: name ?? "مشروع \(df.string(from: Date()))")
        save(p)
        return p
    }

    func delete(_ id: UUID) {
        try? FileManager.default.removeItem(at: folder(id))
        projects.removeAll { $0.id == id }
    }

    func rename(_ id: UUID, to name: String) {
        guard var p = project(id), !name.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        p.name = name
        save(p)
    }

    func duplicate(_ id: UUID) {
        guard var p = project(id) else { return }
        let old = folder(id)
        p.id = UUID()
        p.name += " (نسخة)"
        p.created = Date()
        do {
            try FileManager.default.copyItem(at: old, to: folder(p.id))
            save(p)
        } catch { Diag.shared.log("فشل نسخ المشروع: \(error)") }
    }

    /// نسخ ملف فيديو إلى مجلد المشروع وإرجاع مقطع جاهز.
    func addMedia(projectID: UUID, from src: URL, isPhoto: Bool = false) async throws -> Clip {
        let fm = FileManager.default
        let ext = src.pathExtension.isEmpty ? "mov" : src.pathExtension.lowercased()
        let name = UUID().uuidString + "." + ext
        let dst = mediaURL(projectID, name)
        try fm.createDirectory(at: mediaFolder(projectID), withIntermediateDirectories: true)

        let scoped = src.startAccessingSecurityScopedResource()
        defer { if scoped { src.stopAccessingSecurityScopedResource() } }
        if src.path.hasPrefix(fm.temporaryDirectory.path) {
            try fm.moveItem(at: src, to: dst)
        } else {
            try fm.copyItem(at: src, to: dst)
        }

        let asset = AVURLAsset(url: dst)
        let dur = try await asset.load(.duration).seconds
        let hasVideo = !(try await asset.loadTracks(withMediaType: .video)).isEmpty
        guard dur.isFinite, dur > 0.05, hasVideo else {
            try? fm.removeItem(at: dst)
            throw StoreError.notVideo
        }
        Diag.shared.log("استيراد \(src.lastPathComponent) مدة \(String(format: "%.1f", dur))")
        return Clip(fileName: name, sourceDuration: dur, isPhoto: isPhoto)
    }

    /// نقل ملف ناتج (محسّن) إلى وسائط المشروع وإرجاع اسمه
    func adopt(projectID: UUID, file: URL) throws -> String {
        let name = UUID().uuidString + "." + (file.pathExtension.isEmpty ? "mov" : file.pathExtension)
        try FileManager.default.createDirectory(at: mediaFolder(projectID), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: file, to: mediaURL(projectID, name))
        return name
    }

    /// صورة ← فيديو قصير ← مقطع
    func addPhoto(projectID: UUID, from src: URL) async throws -> Clip {
        let scoped = src.startAccessingSecurityScopedResource()
        defer { if scoped { src.stopAccessingSecurityScopedResource() } }
        let video = try await PhotoVideo.make(from: src)
        return try await addMedia(projectID: projectID, from: video, isPhoto: true)
    }

    /// صورة شعار أو ملصق ← عنصر فوق الفيديو
    func addSticker(projectID: UUID, from src: URL) throws -> StickerItem {
        let fm = FileManager.default
        let scoped = src.startAccessingSecurityScopedResource()
        defer { if scoped { src.stopAccessingSecurityScopedResource() } }
        let ext = src.pathExtension.isEmpty ? "png" : src.pathExtension.lowercased()
        let file = UUID().uuidString + "." + ext
        let dst = mediaURL(projectID, file)
        try fm.createDirectory(at: mediaFolder(projectID), withIntermediateDirectories: true)
        if src.path.hasPrefix(fm.temporaryDirectory.path) { try fm.moveItem(at: src, to: dst) } else { try fm.copyItem(at: src, to: dst) }
        guard let s = CGImageSourceCreateWithURL(dst as CFURL, nil),
              let img = CGImageSourceCreateThumbnailAtIndex(s, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 200] as CFDictionary) else {
            try? fm.removeItem(at: dst)
            throw NSError(domain: "laqta", code: 31, userInfo: [NSLocalizedDescriptionKey: "تعذر قراءة الصورة"])
        }
        return StickerItem(fileName: file, aspect: Double(img.height) / Double(max(1, img.width)))
    }

    /// ملف صوتي (أو صوت فيديو) ← عنصر موسيقى
    func addAudio(projectID: UUID, from src: URL, name: String) async throws -> AudioItem {
        let fm = FileManager.default
        let ext = src.pathExtension.isEmpty ? "m4a" : src.pathExtension.lowercased()
        let file = UUID().uuidString + "." + ext
        let dst = mediaURL(projectID, file)
        try fm.createDirectory(at: mediaFolder(projectID), withIntermediateDirectories: true)
        let scoped = src.startAccessingSecurityScopedResource()
        defer { if scoped { src.stopAccessingSecurityScopedResource() } }
        if src.path.hasPrefix(fm.temporaryDirectory.path) { try fm.moveItem(at: src, to: dst) }
        else { try fm.copyItem(at: src, to: dst) }
        let asset = AVURLAsset(url: dst)
        let dur = try await asset.load(.duration).seconds
        let hasAudio = !(try await asset.loadTracks(withMediaType: .audio)).isEmpty
        guard dur.isFinite, dur > 0.2, hasAudio else {
            try? fm.removeItem(at: dst)
            throw NSError(domain: "laqta", code: 30, userInfo: [NSLocalizedDescriptionKey: "الملف لا يحتوي صوتاً"])
        }
        Diag.shared.log("استيراد صوت \(name) مدة \(Int(dur))")
        return AudioItem(fileName: file, name: name, sourceDuration: dur)
    }

    /// حجم كل المشاريع على الجهاز
    func totalSize() -> Int64 {
        let e = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.fileSizeKey])
        var sum: Int64 = 0
        while let u = e?.nextObject() as? URL {
            sum += Int64((try? u.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
        return sum
    }
}
