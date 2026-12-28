import UIKit

/// In place of the bar while the keys write into the keyboard itself: a search with what was found, or a new word or phrase.
final class FindView: UIView {
    struct Line {
        var text = "", hint = "", none = "", found = [String](), isEmoji = false
        /// There is something to keep: a button for it, as on the return key.
        var saves = false
    }
    var pick: (String) -> Void = { _ in }, close: () -> Void = {}, save: () -> Void = {}
    private let asked = UILabel(), end = UIButton(type: .system), row = UIScrollView(), none = UILabel(), keep = UIButton(type: .system)
    private var line = Line()

    override init(frame: CGRect) {
        super.init(frame: frame)
        accessibilityIdentifier = "find"
        asked.font = .systemFont(ofSize: 16, weight: .medium); asked.lineBreakMode = .byTruncatingHead; asked.accessibilityIdentifier = "find-asked"
        end.setImage(symbol("xmark", 14, .semibold), for: .normal); end.accessibilityLabel = "Cancel"; end.accessibilityIdentifier = "find-end"
        end.addAction(UIAction { [weak self] _ in self?.close() }, for: .touchUpInside)
        keep.setTitle("Save", for: .normal); keep.titleLabel?.font = .systemFont(ofSize: 16, weight: .semibold); keep.accessibilityIdentifier = "find-save"
        keep.addAction(UIAction { [weak self] _ in self?.save() }, for: .touchUpInside)
        row.showsHorizontalScrollIndicator = false
        none.font = .systemFont(ofSize: 14)
        for v in [asked, end, row, none, keep] { addSubview(v) }
    }
    required init?(coder: NSCoder) { nil }

    func show(_ l: Line, _ p: Palette) {
        line = l
        backgroundColor = p.ground ?? p.back; end.tintColor = p.ink; keep.tintColor = p.ink; keep.isHidden = !l.saves
        asked.text = l.text.isEmpty ? l.hint : l.text; asked.textColor = l.text.isEmpty ? p.faint : p.ink
        none.text = l.found.isEmpty ? l.none : ""; none.textColor = p.faint
        row.subviews.forEach { $0.removeFromSuperview() }
        var x: CGFloat = 0
        for (i, e) in l.found.prefix(l.isEmoji ? 40 : 12).enumerated() {
            let b = UIButton(type: .custom)
            if l.isEmoji {
                b.setTitle(e, for: .normal); b.titleLabel?.font = .systemFont(ofSize: 28); b.frame = CGRect(x: x, y: 0, width: 42, height: 46); x += 42
            } else {
                b.setTitle(e.split(whereSeparator: \.isWhitespace).prefix(30).joined(separator: " "), for: .normal)
                b.titleLabel?.font = .systemFont(ofSize: 15); b.titleLabel?.lineBreakMode = .byTruncatingTail
                b.setTitleColor(p.ink, for: .normal); b.backgroundColor = p.key; b.layer.cornerRadius = 9; b.layer.cornerCurve = .continuous
                let w = min(170, b.intrinsicContentSize.width + 24)
                b.contentEdgeInsets = UIEdgeInsets(top: 0, left: 10, bottom: 0, right: 10)
                b.frame = CGRect(x: x, y: 6, width: w, height: 34); x += w + 6
            }
            b.accessibilityIdentifier = "found-\(i)"; b.addAction(UIAction { [weak self] _ in self?.pick(e) }, for: .touchUpInside)
            row.addSubview(b)
        }
        row.contentSize = CGSize(width: x, height: 40); row.contentOffset = .zero
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width, h = bounds.height
        end.frame = CGRect(x: 2, y: 0, width: 42, height: h); keep.frame = CGRect(x: w - 62, y: 0, width: 58, height: h)
        let right = line.saves ? w - 66 : w - 2
        // alone it has all the room, else what was found needs most of it
        let alone = line.found.isEmpty && line.none.isEmpty
        let wide = alone ? right - 46 : line.isEmoji ? 92 : min(right - 146, max(92, asked.intrinsicContentSize.width))
        asked.frame = CGRect(x: 46, y: 0, width: wide, height: h)
        row.frame = CGRect(x: 52 + wide, y: 0, width: max(0, right - 52 - wide), height: h); none.frame = row.frame
    }
}
