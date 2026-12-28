import UIKit

/// What iOS opens when the keyboard is chosen.
final class KeyboardViewController: UIInputViewController, Page {
    private final class Back: UIInputView, UIInputViewAudioFeedback { var enableInputClicksWhenVisible: Bool { true } }

    private var board: Board?
    private var tall: NSLayoutConstraint?, back: UIInputView?
    private let globe = UIButton(type: .custom)

    override func viewDidLoad() {
        super.viewDidLoad()
        let back = Back(frame: CGRect(x: 0, y: 0, width: 390, height: Board.height(landscape: false)), inputViewStyle: .keyboard)
        back.allowsSelfSizing = true
        inputView = back; self.back = back
        setUp()
        // iOS wants the touch itself for its list of keyboards
        globe.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)
    }

    private func setUp() {
        guard board == nil, let back else { return }
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Keyboard")
        guard let board = Board(folder: folder) else { return }
        self.board = board
        board.typist.page = self; board.onTray = true
        board.resized = { [weak self] in self?.setHeight() }
        board.translatesAutoresizingMaskIntoConstraints = false
        back.addSubview(board)
        let h = back.heightAnchor.constraint(equalToConstant: board.height(landscape: false))
        h.priority = UILayoutPriority(999); tall = h
        NSLayoutConstraint.activate([board.leadingAnchor.constraint(equalTo: back.leadingAnchor), board.trailingAnchor.constraint(equalTo: back.trailingAnchor),
                                     board.topAnchor.constraint(equalTo: back.topAnchor), board.bottomAnchor.constraint(equalTo: back.bottomAnchor), h])
        globe.isHidden = true; board.addSubview(globe)
        requestSupplementaryLexicon { [weak self] lexicon in
            var names = Set<String>(), shortcuts = [String: String]()
            for e in lexicon.entries {
                let typed = e.userInput.lowercased()
                if typed == e.documentText.lowercased() { names.insert(typed) } else { shortcuts[typed] = e.documentText }
            }
            DispatchQueue.main.async { self?.board?.add(names: names, shortcuts: shortcuts) }
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        setUp()
        board?.hasAccess = hasFullAccess
        adapt(); board?.appeared()
    }

    override func viewDidDisappear(_ animated: Bool) { super.viewDidDisappear(animated); board?.left() }
    override func didReceiveMemoryWarning() { super.didReceiveMemoryWarning(); board?.tight() }
    override func traitCollectionDidChange(_ old: UITraitCollection?) { super.traitCollectionDidChange(old); adapt() }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        setHeight()
        board?.globe = needsInputModeSwitchKey
    }

    private func setHeight() {
        guard let board else { return }
        let screen = view.window?.windowScene?.screen.bounds.size ?? .zero, h = board.height(landscape: screen.width > screen.height)
        if tall?.constant != h { tall?.constant = h }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        globe.isHidden = !needsInputModeSwitchKey
        if let f = board?.globeFrame { globe.frame = f; board?.bringSubviewToFront(globe) }
    }

    override func textDidChange(_ textInput: UITextInput?) { super.textDidChange(textInput); adapt(); board?.typist.arrived() }
    override func selectionDidChange(_ textInput: UITextInput?) { super.selectionDidChange(textInput); board?.typist.arrived() }

    private func adapt() {
        guard let board else { return }
        let p = textDocumentProxy
        board.dress(dark: p.keyboardAppearance == .dark || traitCollection.userInterfaceStyle == .dark)
        board.typist.field = Field(p)
        let (name, strong) = Board.enterName(p.returnKeyType ?? .default)
        board.enterKey(name, strong: strong)
    }

    // MARK: Page

    var before: String { textDocumentProxy.documentContextBeforeInput ?? "" }
    var after: String { textDocumentProxy.documentContextAfterInput ?? "" }
    func insert(_ text: String) { textDocumentProxy.insertText(text) }
    func deleteBackward() { textDocumentProxy.deleteBackward() }
    func move(by characters: Int) { textDocumentProxy.adjustTextPosition(byCharacterOffset: characters) }
}
