import UIKit

@main final class App: UIResponder, UIApplicationDelegate {}

/// A page to type on. `-real YES` leaves the keyboard to iOS, so that the installed extension comes up.
final class Scene: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let s = scene as? UIWindowScene else { return }
        let w = UIWindow(windowScene: s), d = UserDefaults.standard
        w.overrideUserInterfaceStyle = d.bool(forKey: "light") ? .light : .dark
        w.rootViewController = Sheet(); w.makeKeyAndVisible(); window = w
    }
}

final class Sheet: UIViewController, UITextViewDelegate, Page {
    private final class Back: UIInputView, UIInputViewAudioFeedback {
        var enableInputClicksWhenVisible: Bool { true }
        var tall = Board.height(landscape: false) { didSet { invalidateIntrinsicContentSize() } }
        override var intrinsicContentSize: CGSize { CGSize(width: UIView.noIntrinsicMetric, height: tall) }
    }
    private let paper = UITextView()
    private var board: Board?

    override func viewDidLoad() {
        super.viewDidLoad()
        let d = UserDefaults.standard
        view.backgroundColor = .systemBackground
        paper.font = .systemFont(ofSize: 20); paper.accessibilityIdentifier = "paper"; paper.delegate = self
        paper.frame = view.bounds.inset(by: UIEdgeInsets(top: 70, left: 16, bottom: 400, right: 16)); paper.autoresizingMask = [.flexibleWidth]
        view.addSubview(paper)
        if let c = d.string(forKey: "copy") { UIPasteboard.general.string = c }
        guard !d.bool(forKey: "real") else { return }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("board-" + UUID().uuidString)
        guard let b = Board(folder: folder, store: UserDefaults(suiteName: "board-" + UUID().uuidString)!) else { return }
        let back = Back(frame: CGRect(x: 0, y: 0, width: view.bounds.width, height: Board.height(landscape: false)), inputViewStyle: .keyboard)
        back.allowsSelfSizing = true
        b.frame = back.bounds; b.autoresizingMask = [.flexibleWidth, .flexibleHeight]; back.addSubview(b)
        b.resized = { [weak b, weak back, unowned self] in if let b { back?.tall = b.height(landscape: false); self.paper.reloadInputViews() } }
        b.typist.page = self; b.hasAccess = true; b.dress(dark: !d.bool(forKey: "light")); b.typist.field = Field(paper)
        paper.inputView = back; board = b
    }
    override func viewDidAppear(_ animated: Bool) { super.viewDidAppear(animated); paper.becomeFirstResponder(); board?.appeared() }
    func textViewDidChangeSelection(_ t: UITextView) { board?.typist.arrived() }

    var before: String { (paper.text as NSString).substring(to: paper.selectedRange.location) }
    var after: String { (paper.text as NSString).substring(from: NSMaxRange(paper.selectedRange)) }
    func insert(_ text: String) { paper.insertText(text) }
    func deleteBackward() { paper.deleteBackward() }
    func move(by n: Int) { paper.selectedRange.location = max(0, min((paper.text as NSString).length, paper.selectedRange.location + n)) }
}
