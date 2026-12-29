import os
import UIKit

/// What iOS opens when the keyboard is chosen.
final class KeyboardViewController: UIInputViewController, Page {
    private final class Back: UIInputView, UIInputViewAudioFeedback { var enableInputClicksWhenVisible: Bool { true } }

    private var board: Board?
    private var tall: NSLayoutConstraint?, back: UIInputView?
    private static var lexiconAsked = false
    private let globe = UIButton(type: .custom)

    /// Which of iOS's many this is, and what it was told: once iOS showed a picture of the keyboard and never told it to appear.
    private static let log = Logger(subsystem: "io.github.seifonyx.keyboard", category: "steps")
    private static var made = 0
    private lazy var number: Int = { Self.made += 1; return Self.made }()
    private func step(_ what: String) { let n = number; Self.log.notice("step \(n, privacy: .public) \(what, privacy: .public)") }

    override func viewDidLoad() {
        super.viewDidLoad()
        step("loaded")
        // iOS waits a moment only. If it has to start the process first, that can be too long: it stays with the keyboard it has,
        // and the next switch works (simulator, 29 December 2026: 6.5 s on a slow Mac). Counted, for the phone to tell.
        let diary = Diary(store: .standard)
        if number == 1 { let ms = Diary.sinceStart(); step("cold, \(ms) ms"); diary.started(ms) }
        // it may be gone by then, so its number is asked for
        let n = number
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { if Self.shown.remove(n) == nil { diary.dropped() } }
        let back = Back(frame: CGRect(x: 0, y: 0, width: 390, height: Board.height(landscape: false)), inputViewStyle: .keyboard)
        back.allowsSelfSizing = true
        inputView = back; self.back = back
        let h = back.heightAnchor.constraint(equalToConstant: Board.height(landscape: false))
        h.priority = UILayoutPriority(999); h.isActive = true; tall = h
        // iOS wants the touch itself for its list of keyboards
        globe.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)
    }

    /// Those that have a board, the oldest first.
    private final class Weak { weak var it: KeyboardViewController?; init(_ v: KeyboardViewController) { it = v } }
    private static var full = [Weak]()
    private var wasShown = false
    private static var shown = Set<Int>()

    /// An app that is closed with the keyboard up never says so. iOS lets go of this then, but not of its view, and the board in it would
    /// stay: 17 after 15 closed apps (simulator, 29 December 2026). So it goes with this one.
    deinit { step("gone"); empty() }

    /// And if iOS does keep this: six may stay, for the apps that are open at once in Tandem. One that is still there after all gets a
    /// new board when it is written in.
    private static func makeRoom() {
        full.removeAll { $0.it?.board == nil }
        while full.count > 5 { full.removeFirst().it?.empty() }
    }
    private func empty() { board?.left(); board?.removeFromSuperview(); board = nil }
    private func fillAgain() {
        guard board == nil, wasShown, view.window != nil else { return }
        setUp(); board?.hasAccess = hasFullAccess; adapt(); board?.appeared()
    }

    /// Only when it is about to be seen, and thrown away when it no longer is: iOS makes one of these at every switch, sometimes one
    /// that is never shown, and doesn't let go of
    /// the old ones. 35 were there after 34 switches (simulator, 29 December 2026), and with all their words each that was 175 MB.
    private func setUp() {
        guard board == nil, let back else { return }
        Self.makeRoom()
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Keyboard")
        guard let board = Board(folder: folder) else { return }
        self.board = board; Self.full.append(Weak(self))
        board.typist.page = self; board.onTray = true
        board.resized = { [weak self] in self?.setHeight() }
        board.translatesAutoresizingMaskIntoConstraints = false
        back.addSubview(board)
        NSLayoutConstraint.activate([board.leadingAnchor.constraint(equalTo: back.leadingAnchor), board.trailingAnchor.constraint(equalTo: back.trailingAnchor),
                                     board.topAnchor.constraint(equalTo: back.topAnchor), board.bottomAnchor.constraint(equalTo: back.bottomAnchor)])
        globe.isHidden = true; board.addSubview(globe)
        setHeight()
        // what it brings is kept with the words
        guard !Self.lexiconAsked else { return }
        Self.lexiconAsked = true
        let owner = board.typist.brain.owner
        requestSupplementaryLexicon { lexicon in
            var names = Set<String>(), shortcuts = [String: String]()
            for e in lexicon.entries {
                let typed = e.userInput.lowercased()
                if typed == e.documentText.lowercased() { names.insert(typed) } else { shortcuts[typed] = e.documentText }
            }
            DispatchQueue.main.async { owner.names = names; owner.shortcuts = shortcuts }
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated); step("will appear"); wasShown = true; Self.shown.insert(number)
        setUp()
        board?.hasAccess = hasFullAccess
        adapt(); board?.appeared()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated); step("appeared")
        if board == nil { setUp(); board?.hasAccess = hasFullAccess; adapt(); board?.appeared() }
    }

    override func viewWillDisappear(_ animated: Bool) { super.viewWillDisappear(animated); step("will disappear") }
    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated); step("disappeared"); wasShown = false
        empty()
    }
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

    override func textDidChange(_ textInput: UITextInput?) { super.textDidChange(textInput); fillAgain(); adapt(); board?.typist.arrived() }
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
