import UIKit

final class KeyInputView: UIInputView, UIInputViewAudioFeedback {
    var enableInputClicksWhenVisible: Bool { true }
}

@objc(KeyboardViewController)
final class KeyboardViewController: UIInputViewController, KeyTarget {
    private let core = KeyboardCore()
    private var tall: NSLayoutConstraint?

    override func loadView() {
        let v = KeyInputView(frame: CGRect(x: 0, y: 0, width: 390, height: 300), inputViewStyle: .keyboard)
        v.allowsSelfSizing = true
        inputView = v
        view = v
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        core.pad = traitCollection.userInterfaceIdiom == .pad
        core.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(core)
        let h = core.heightAnchor.constraint(equalToConstant: core.wantedHeight)
        h.priority = UILayoutPriority(999)
        tall = h
        NSLayoutConstraint.activate([
            core.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            core.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            core.topAnchor.constraint(equalTo: view.topAnchor),
            core.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            h,
        ])
        core.onHeight = { [weak self] in self?.tall?.constant = $0 }
        core.onConfig = { SharedBox.save($0) }
        core.apply(SharedBox.config())
        core.target = self
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        let c = SharedBox.config()
        if c != core.cfg { core.apply(c) }
        look()
        core.appeared()
        SharedBox.save(KeyboardReport(fullAccess: hasFullAccess, configDate: c.updated, note: SharedBox.channels))
    }
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        core.disappeared()
    }
    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        core.compact = traitCollection.verticalSizeClass == .compact && !core.pad
    }
    override func textDidChange(_ t: UITextInput?) { look(); core.sync() }
    override func selectionDidChange(_ t: UITextInput?) { core.sync() }
    override func traitCollectionDidChange(_ p: UITraitCollection?) { super.traitCollectionDidChange(p); look() }

    private func look() {
        switch textDocumentProxy.keyboardAppearance {
        case .dark: core.systemDark = true
        case .light: core.systemDark = false
        default: core.systemDark = traitCollection.userInterfaceStyle == .dark
        }
    }

    // MARK: KeyTarget
    var before: String { textDocumentProxy.documentContextBeforeInput ?? "" }
    var after: String { textDocumentProxy.documentContextAfterInput ?? "" }
    var selected: String { textDocumentProxy.selectedText ?? "" }
    var plain: Bool {
        let p = textDocumentProxy
        switch p.keyboardType {
        case .URL, .emailAddress, .numberPad, .phonePad, .decimalPad, .asciiCapableNumberPad: return true
        default: return p.isSecureTextEntry ?? false
        }
    }
    var mailField: Bool {
        if textDocumentProxy.keyboardType == .emailAddress { return true }
        guard let c = textDocumentProxy.textContentType else { return false }
        return c == .emailAddress || c == .username
    }
    var blind: Bool { before.isEmpty && after.isEmpty && selected.isEmpty && textDocumentProxy.hasText }
    var noFix: Bool { textDocumentProxy.autocorrectionType == .no }
    var sentences: Bool { ![.some(.none), .some(.allCharacters)].contains(textDocumentProxy.autocapitalizationType) && !plain && !noFix }
    var returnTitle: String {
        switch textDocumentProxy.returnKeyType {
        case .go: return "انتقال"
        case .search, .google, .yahoo: return "بحث"
        case .send: return "إرسال"
        case .next: return "التالي"
        case .done: return "تم"
        case .join: return "انضمام"
        case .route: return "الطريق"
        case .continue: return "متابعة"
        default: return ""
        }
    }
    var returnActive: Bool { !returnTitle.isEmpty }
    var showGlobe: Bool { needsInputModeSwitchKey }
    var fullAccess: Bool { hasFullAccess }
    func insert(_ s: String) { textDocumentProxy.insertText(s) }
    func deleteBack() { textDocumentProxy.deleteBackward() }
    func move(_ n: Int) { textDocumentProxy.adjustTextPosition(byCharacterOffset: n) }
    func nextKeyboard() { advanceToNextInputMode() }
    func hide() { dismissKeyboard() }
}
