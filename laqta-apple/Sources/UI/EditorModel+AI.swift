import SwiftUI

/// أدوات الذكاء: تحسين الصوت، رفع الدقة، تتبع الوجه
extension EditorModel {

    /// تشغيل مهمة طويلة مع شريط تقدم في المحرر
    private func runAI(_ title: String, _ work: @escaping @MainActor (@escaping @Sendable (Double) -> Void) async throws -> Void) {
        guard aiTitle == nil else { return }
        pause()
        aiTitle = title
        aiProgress = 0
        Platform.keepAwake(true)
        aiTask = Task { @MainActor in
            defer { aiTitle = nil; aiTask = nil; Platform.keepAwake(false) }
            do {
                try await work { @Sendable [weak self] p in Task { @MainActor in self?.aiProgress = p } }
            } catch is CancellationError {
            } catch {
                Diag.shared.log("فشل \(title): \(error)")
                errorText = error.localizedDescription
            }
        }
    }

    func cancelAI() { aiTask?.cancel() }

    func enhanceClipAudio() {
        guard let c = selectedClip else { return }
        let id = c.id, src = mediaURL(c.fileName), pid = project.id
        runAI("تحسين الصوت") { [weak self] progress in
            let out = try await AudioEnhancer.enhance(src, progress: progress)
            guard let self else { return }
            let name = try self.store.adopt(projectID: pid, file: out)
            self.updateClip(id) { $0.audioFile = name }
        }
    }

    func upscaleClip() {
        guard let c = selectedClip else { return }
        let id = c.id, src = mediaURL(c.fileName), pid = project.id, old = c.fileName
        runAI("رفع الدقة") { [weak self] progress in
            let out = try await VideoEnhancer.upscale(src, progress: progress)
            guard let self else { return }
            let name = try self.store.adopt(projectID: pid, file: out)
            self.updateClip(id) { $0.originalFile = $0.originalFile ?? old; $0.fileName = name }
        }
    }

    func revertUpscale() {
        guard let c = selectedClip, let o = c.originalFile else { return }
        updateClip(c.id) { $0.fileName = o; $0.originalFile = nil }
    }

    func trackFace() {
        guard let c = selectedClip else { return }
        let id = c.id, src = mediaURL(c.fileName), dur = c.sourceDuration
        runAI("تتبع الوجه") { [weak self] progress in
            let r = try await SmartFrame.analyze(src, duration: dur, progress: progress)
            self?.updateClip(id) { $0.trackX = r.x; $0.trackY = r.y; $0.trackStep = r.step; $0.track = true }
        }
    }

    func enhanceAudioItem() {
        guard let a = selectedAudio else { return }
        let id = a.id, src = mediaURL(a.fileName), pid = project.id, old = a.fileName
        runAI("تحسين الصوت") { [weak self] progress in
            let out = try await AudioEnhancer.enhance(src, progress: progress)
            guard let self else { return }
            let name = try self.store.adopt(projectID: pid, file: out)
            self.updateAudio(id) { $0.originalFile = $0.originalFile ?? old; $0.fileName = name }
        }
    }

    func updateClip(_ id: UUID, _ f: (inout Clip) -> Void) {
        guard let i = project.clips.firstIndex(where: { $0.id == id }) else { return }
        var c = project.clips[i]
        f(&c)
        guard c != project.clips[i] else { return }
        mutate { $0.clips[i] = c }
    }
}
