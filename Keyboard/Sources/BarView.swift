import UIKit

/// Above the keys: the clipboard, and three words.
final class BarView: UIView {
    var palette = Palette.night { didSet { paint() } }
    var chosen: (Typist.Choice) -> Void = { _ in }
    var openClips: () -> Void = {}
    var pasteNew: () -> Void = {}

    private let clip = UIButton(type: .system)
    private let cells = (0..<3).map { _ in UIButton(type: .custom) }
    private let lines = (0..<2).map { _ in UIView() }
    private var choices = [Typist.Choice]()
    private var fresh: String?

    override init(frame: CGRect) {
        super.init(frame: frame)
        clip.setImage(symbol("doc.on.clipboard", 17), for: .normal)
        clip.accessibilityLabel = "Clipboard"; clip.accessibilityIdentifier = "bar-clipboard"
        clip.addAction(UIAction { [weak self] _ in self?.openClips() }, for: .touchUpInside)
        addSubview(clip)
        for l in lines { addSubview(l) }
        for (i, b) in cells.enumerated() {
            b.titleLabel?.lineBreakMode = .byTruncatingMiddle
            b.titleLabel?.adjustsFontSizeToFitWidth = true; b.titleLabel?.minimumScaleFactor = 0.75
            b.layer.cornerRadius = 9; b.layer.cornerCurve = .continuous
            b.accessibilityIdentifier = "bar-\(i)"
            b.addAction(UIAction { [weak self] _ in self?.tapped(i) }, for: .touchUpInside)
            addSubview(b)
        }
        paint()
    }
    required init?(coder: NSCoder) { nil }

    /// `new`: something was copied a moment ago and nothing is typed yet.
    func show(_ c: [Typist.Choice], new: String?) { choices = c; fresh = new; paint() }

    private func tapped(_ i: Int) {
        if fresh != nil, i == 0 { pasteNew(); return }
        let k = slot(i)
        if k < choices.count { chosen(choices[k]) }
    }

    private func slot(_ i: Int) -> Int { fresh == nil ? i : i - 1 }

    private func paint() {
        clip.tintColor = palette.faint
        for l in lines { l.backgroundColor = palette.line }
        for (i, b) in cells.enumerated() {
            let k = slot(i)
            if fresh != nil, i == 0 {
                b.setTitle(" Paste", for: .normal); b.setImage(symbol("arrow.down.doc", 14), for: .normal)
                b.tintColor = palette.onAccent; b.setTitleColor(palette.onAccent, for: .normal); b.backgroundColor = palette.accent
                b.titleLabel?.font = .systemFont(ofSize: 16, weight: .medium); b.isHidden = false; b.accessibilityLabel = "Paste what was copied"
                continue
            }
            b.isHidden = !choices.indices.contains(k)
            guard !b.isHidden else { b.setTitle("", for: .normal); b.accessibilityLabel = nil; continue }
            let c = choices[k]
            let returns = c.kind == .back || c.kind == .restore
            b.setImage(returns ? symbol("arrow.uturn.backward", 12, .semibold) : nil, for: .normal)
            b.tintColor = palette.faint
            b.setTitle(c.kind == .typed ? "\u{201C}\(c.text)\u{201D}" : returns ? " " + c.text : c.kind == .sum ? "= " + c.text : c.text.replacingOccurrences(of: "\n", with: " "), for: .normal)
            b.accessibilityLabel = returns ? "Put back \(c.text)" : c.text
            b.backgroundColor = c.kind == .fix ? palette.accent : .clear
            b.setTitleColor(c.kind == .fix ? palette.onAccent : c.kind == .typed || returns ? palette.faint : palette.ink, for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: c.kind == .emoji ? 25 : 16, weight: c.kind == .fix ? .semibold : .regular)
        }
        // a line only between two plain words
        for (i, l) in lines.enumerated() { l.isHidden = cells[i].isHidden || cells[i + 1].isHidden || [i, i + 1].contains { cells[$0].backgroundColor != .clear } }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        clip.frame = CGRect(x: 3, y: 0, width: 46, height: bounds.height)
        let x = clip.frame.maxX, w = (bounds.width - x - 6) / 3
        for (i, b) in cells.enumerated() { b.frame = CGRect(x: x + CGFloat(i) * w, y: 0, width: w, height: bounds.height).insetBy(dx: 3, dy: 5) }
        for (i, l) in lines.enumerated() { l.frame = CGRect(x: x + CGFloat(i + 1) * w, y: bounds.midY - 10, width: 1, height: 20) }
    }
}
