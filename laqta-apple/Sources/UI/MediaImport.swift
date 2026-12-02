import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

/// ملف يُستلم من الصور كملف مؤقت.
struct PickedFile: Transferable {
    let url: URL
    static func copy(_ received: ReceivedTransferredFile, _ fallbackExt: String) throws -> PickedFile {
        let ext = received.file.pathExtension.isEmpty ? fallbackExt : received.file.pathExtension
        let dst = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "." + ext)
        try FileManager.default.copyItem(at: received.file, to: dst)
        return PickedFile(url: dst)
    }
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { SentTransferredFile($0.url) } importing: { try copy($0, "mov") }
        FileRepresentation(contentType: .image) { SentTransferredFile($0.url) } importing: { try copy($0, "jpg") }
    }
}

enum MediaImport {
    static func isImage(_ url: URL) -> Bool {
        UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) ?? false
    }

    /// اختيارات الصور (فيديو أو صورة) ← مقاطع داخل المشروع
    @MainActor
    static func clips(from items: [PhotosPickerItem], projectID: UUID, store: ProjectStore) async -> (clips: [Clip], failed: Int) {
        var out: [Clip] = []
        var failed = 0
        for item in items {
            do {
                guard let f = try await item.loadTransferable(type: PickedFile.self) else { failed += 1; continue }
                let photo = !item.supportedContentTypes.contains { $0.conforms(to: .movie) } || isImage(f.url)
                out.append(photo ? try await store.addPhoto(projectID: projectID, from: f.url)
                                 : try await store.addMedia(projectID: projectID, from: f.url))
            } catch {
                Diag.shared.log("فشل استيراد من الصور: \(error)")
                failed += 1
            }
        }
        return (out, failed)
    }

    @MainActor
    static func clips(from urls: [URL], projectID: UUID, store: ProjectStore) async -> (clips: [Clip], failed: Int) {
        var out: [Clip] = []
        var failed = 0
        for u in urls {
            do {
                out.append(isImage(u) ? try await store.addPhoto(projectID: projectID, from: u)
                                      : try await store.addMedia(projectID: projectID, from: u))
            } catch {
                Diag.shared.log("فشل استيراد ملف: \(error)")
                failed += 1
            }
        }
        return (out, failed)
    }

    /// موسيقى من الملفات أو صوت فيديو من الصور
    @MainActor
    static func audios(from urls: [URL], projectID: UUID, store: ProjectStore) async -> [AudioItem] {
        var out: [AudioItem] = []
        for u in urls {
            let name = u.deletingPathExtension().lastPathComponent
            if let a = try? await store.addAudio(projectID: projectID, from: u, name: name) { out.append(a) }
        }
        return out
    }

    @MainActor
    static func audios(from items: [PhotosPickerItem], projectID: UUID, store: ProjectStore) async -> [AudioItem] {
        var out: [AudioItem] = []
        for item in items {
            guard let f = try? await item.loadTransferable(type: PickedFile.self) else { continue }
            if let a = try? await store.addAudio(projectID: projectID, from: f.url, name: "صوت من فيديو") { out.append(a) }
        }
        return out
    }
}

/// غطاء انتظار أثناء الاستيراد
struct BusyOverlay: View {
    let text: String
    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(spacing: 12) {
                ProgressView().controlSize(.large).tint(.white)
                Text(text).font(.subheadline)
            }
            .padding(26)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 16))
        }
    }
}
