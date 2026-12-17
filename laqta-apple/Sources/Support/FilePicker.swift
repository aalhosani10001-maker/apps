import SwiftUI
import UniformTypeIdentifiers

#if os(iOS)
import UIKit

/// نافذة الملفات من نظام الآيفون مباشرة.
/// نسخة واجهة سويفت (fileImporter) تفقد الاختيار عندما تتحدث الشاشة خلفها (المحرر يتحدث باستمرار)،
/// فيضغط المستخدم على الملف ولا يحدث شيء. هنا نعرضها بأنفسنا ونحتفظ بها حتى يختار.
final class FilePickerPresenter: NSObject, UIDocumentPickerDelegate {
    static let shared = FilePickerPresenter()
    private var onPick: (([URL]) -> Void)?

    func present(types: [UTType], multiple: Bool, onPick: @escaping ([URL]) -> Void, attempt: Int = 0) {
        guard let top = Self.topViewController() else { return }
        // ننتظر حتى تختفي أي قائمة اختيارات ما زالت تُغلق
        if top.isBeingDismissed || top.isBeingPresented || top is UIAlertController {
            guard attempt < 20 else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                self.present(types: types, multiple: multiple, onPick: onPick, attempt: attempt + 1)
            }
            return
        }
        let vc = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
        vc.allowsMultipleSelection = multiple
        vc.shouldShowFileExtensions = true
        vc.delegate = self
        self.onPick = onPick
        top.present(vc, animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        let f = onPick
        onPick = nil
        Diag.shared.log("الملفات: اختير \(urls.count)")
        f?(urls)
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { onPick = nil }

    static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        let window = scene?.windows.first { $0.isKeyWindow } ?? scene?.windows.first
        var vc = window?.rootViewController
        while let p = vc?.presentedViewController, !p.isBeingDismissed { vc = p }
        return vc
    }
}
#endif

extension View {
    /// اختيار ملفات (عدة ملفات مرة واحدة)
    func filePicker(isPresented: Binding<Bool>, types: [UTType], multiple: Bool = true,
                    onPick: @escaping ([URL]) -> Void) -> some View {
        #if os(iOS)
        return onChange(of: isPresented.wrappedValue) { show in
            guard show else { return }
            isPresented.wrappedValue = false
            FilePickerPresenter.shared.present(types: types, multiple: multiple, onPick: onPick)
        }
        #else
        return fileImporter(isPresented: isPresented, allowedContentTypes: types, allowsMultipleSelection: multiple) { r in
            if case .success(let urls) = r { onPick(urls) }
        }
        #endif
    }
}
