import UIKit

/// The picker of the tabs and of the settings: navy where it is chosen.
func paintPicker(_ s: UISegmentedControl, _ p: Palette, size: CGFloat) {
    s.backgroundColor = p.side; s.selectedSegmentTintColor = p.accent
    s.setTitleTextAttributes([.foregroundColor: p.ink, .font: UIFont.systemFont(ofSize: size)], for: .normal)
    s.setTitleTextAttributes([.foregroundColor: p.onAccent, .font: UIFont.systemFont(ofSize: size, weight: .semibold)], for: .selected)
}

final class HeadCell: UITableViewCell {
    let head = SectionHead()
    override init(style: CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear; selectionStyle = .none
        head.frame = contentView.bounds; head.autoresizingMask = [.flexibleWidth, .flexibleHeight]; contentView.addSubview(head)
    }
    required init?(coder: NSCoder) { nil }
}

/// The name of a group, with its buttons at the right.
final class SectionHead: UIView {
    /// A sign or a word. In one line the compiler can't make sense of what has a value and what doesn't.
    struct Button {
        var symbol: String?, title: String?
        var isStrong = false
        let says: String, id: String, act: () -> Void
    }
    private let name = UILabel(), row = UIStackView()

    init() {
        super.init(frame: .zero)
        name.font = .systemFont(ofSize: 13, weight: .medium); name.adjustsFontSizeToFitWidth = true; name.minimumScaleFactor = 0.8
        name.accessibilityTraits = .header
        addSubview(name); addSubview(row)
    }
    required init?(coder: NSCoder) { nil }

    func show(_ text: String, _ buttons: [Button], _ p: Palette) {
        name.text = text; name.textColor = p.faint
        row.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for b in buttons {
            let v = UIButton(type: .system)
            if let s = b.symbol { v.setImage(symbol(s, 16, .medium), for: .normal); v.tintColor = p.ink; v.widthAnchor.constraint(equalToConstant: 46).isActive = true }
            if let t = b.title { v.setTitle(t, for: .normal); v.titleLabel?.font = .systemFont(ofSize: 14, weight: .medium); v.tintColor = b.isStrong ? .systemRed : p.faint; v.widthAnchor.constraint(equalToConstant: 80).isActive = true }
            v.accessibilityLabel = b.says; v.accessibilityIdentifier = b.id
            v.addAction(UIAction { _ in b.act() }, for: .touchUpInside)
            row.addArrangedSubview(v)
        }
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = row.arrangedSubviews.reduce(CGFloat(0)) { $0 + (($1 as? UIButton)?.currentImage == nil ? 80 : 46) }
        row.frame = CGRect(x: bounds.width - w - 8, y: 0, width: w, height: bounds.height)
        name.frame = CGRect(x: 18, y: 4, width: row.frame.minX - 24, height: bounds.height - 4)
    }
}

/// A copy, a word or a phrase, with a button at its end.
final class CardCell: UITableViewCell {
    private let card = UIView(), text = UILabel(), end = UIButton(type: .system), code = UIButton(type: .system)
    var act: () -> Void = {}, take: () -> Void = {}

    override init(style: CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear; selectionStyle = .none
        card.layer.cornerRadius = 9; card.layer.cornerCurve = .continuous
        text.numberOfLines = 3
        end.accessibilityIdentifier = "end"; end.addAction(UIAction { [weak self] _ in self?.act() }, for: .touchUpInside)
        code.titleLabel?.font = .monospacedDigitSystemFont(ofSize: 16, weight: .semibold); code.accessibilityIdentifier = "code"
        code.addAction(UIAction { [weak self] _ in self?.take() }, for: .touchUpInside)
        let row = UIStackView(arrangedSubviews: [code, end])
        for v in [card, text, row] { v.translatesAutoresizingMaskIntoConstraints = false; contentView.addSubview(v) }
        row.setContentHuggingPriority(.required, for: .horizontal); code.setContentCompressionResistancePriority(.required, for: .horizontal)
        text.setContentHuggingPriority(.defaultLow, for: .horizontal); text.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 3), card.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -3),
            card.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 8), card.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -8),
            text.topAnchor.constraint(equalTo: card.topAnchor, constant: 11), text.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -11),
            text.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12), text.trailingAnchor.constraint(equalTo: row.leadingAnchor, constant: -4),
            row.trailingAnchor.constraint(equalTo: card.trailingAnchor), row.topAnchor.constraint(equalTo: card.topAnchor), row.bottomAnchor.constraint(equalTo: card.bottomAnchor),
            end.widthAnchor.constraint(equalToConstant: 44),
        ])
    }
    required init?(coder: NSCoder) { nil }

    func show(_ first: String, under: String?, icon: String? = nil, code number: String? = nil, button: String, _ says: String, isStrong: Bool = false, _ p: Palette) {
        let out = NSMutableAttributedString()
        if let icon, let i = symbol(icon, 13, .medium)?.withTintColor(p.faint, renderingMode: .alwaysOriginal) {
            out.append(NSAttributedString(attachment: NSTextAttachment(image: i))); out.append(NSAttributedString(string: "  "))
        }
        out.append(NSAttributedString(string: first, attributes: [.font: UIFont.systemFont(ofSize: 15), .foregroundColor: p.ink]))
        if let under { out.append(NSAttributedString(string: "\n" + under, attributes: [.font: UIFont.systemFont(ofSize: 13), .foregroundColor: p.faint])) }
        text.attributedText = out; text.lineBreakMode = .byTruncatingTail; text.accessibilityLabel = under.map { first + ", " + $0 } ?? first
        card.backgroundColor = p.key
        code.isHidden = number == nil; code.setTitle(number, for: .normal); code.tintColor = p.ink; code.accessibilityLabel = number.map { "Paste the code \($0)" }
        end.setImage(symbol(button, button == "xmark" ? 12 : 14), for: .normal); end.tintColor = isStrong ? p.ink : p.faint; end.accessibilityLabel = says
    }
    override func setHighlighted(_ h: Bool, animated: Bool) { card.alpha = h ? 0.6 : 1 }
}

/// A setting in the card of its group: a switch, one of three, or a line to read.
final class SettingCell: UITableViewCell {
    private let card = UIView(), line = UIView(), name = UILabel(), toggle = UISwitch(), choice = UISegmentedControl()
    private var switched: (Bool) -> Void = { _ in }, picked: (Int) -> Void = { _ in }
    private var toEnd: NSLayoutConstraint!

    override init(style: CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear; selectionStyle = .none
        card.layer.cornerRadius = 10; card.layer.cornerCurve = .continuous; name.numberOfLines = 0
        toggle.addAction(UIAction { [weak self] _ in guard let self else { return }; self.switched(self.toggle.isOn) }, for: .valueChanged)
        choice.addAction(UIAction { [weak self] _ in guard let self else { return }; self.picked(self.choice.selectedSegmentIndex) }, for: .valueChanged)
        for v in [card, line, name, toggle, choice] { v.translatesAutoresizingMaskIntoConstraints = false; contentView.addSubview(v) }
        toEnd = name.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14)
        let tall = card.heightAnchor.constraint(greaterThanOrEqualToConstant: 46); tall.priority = .init(999)
        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: contentView.topAnchor), card.bottomAnchor.constraint(equalTo: contentView.bottomAnchor), tall,
            card.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 8), card.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -8),
            line.bottomAnchor.constraint(equalTo: card.bottomAnchor), line.heightAnchor.constraint(equalToConstant: 1),
            line.leadingAnchor.constraint(equalTo: name.leadingAnchor), line.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            name.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14), name.topAnchor.constraint(equalTo: card.topAnchor, constant: 9), name.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -9),
            toggle.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12), toggle.centerYAnchor.constraint(equalTo: card.centerYAnchor),
            choice.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -10), choice.centerYAnchor.constraint(equalTo: card.centerYAnchor),
            choice.widthAnchor.constraint(equalToConstant: 204), choice.heightAnchor.constraint(equalToConstant: 32)])
    }
    required init?(coder: NSCoder) { nil }

    func place(isFirst: Bool, isLast: Bool, _ p: Palette) {
        card.backgroundColor = p.key; line.backgroundColor = p.line; line.isHidden = isLast
        var round: CACornerMask = []
        if isFirst { round.formUnion([.layerMinXMinYCorner, .layerMaxXMinYCorner]) }
        if isLast { round.formUnion([.layerMinXMaxYCorner, .layerMaxXMaxYCorner]) }
        card.layer.maskedCorners = round
    }

    private func write(_ text: String, _ size: CGFloat, _ color: UIColor, toggles: Bool = false, picks: Bool = false) {
        name.text = text; name.font = .systemFont(ofSize: size); name.textColor = color
        toggle.isHidden = !toggles; choice.isHidden = !picks; toEnd.isActive = !toggles && !picks
        toggle.accessibilityIdentifier = nil; choice.accessibilityIdentifier = nil
    }
    func showToggle(_ text: String, _ on: Bool, _ id: String, _ p: Palette, act: @escaping (Bool) -> Void) {
        write(text, 16, p.ink, toggles: true)
        switched = act; toggle.isOn = on; toggle.onTintColor = p.accent; toggle.accessibilityIdentifier = id; toggle.accessibilityLabel = text
    }
    func showPick(_ text: String, _ names: [String], _ at: Int, _ id: String, _ p: Palette, act: @escaping (Int) -> Void) {
        write(text, 16, p.ink, picks: true)
        picked = act; choice.removeAllSegments()
        for (i, n) in names.enumerated() { choice.insertSegment(withTitle: n, at: i, animated: false) }
        choice.selectedSegmentIndex = at; choice.accessibilityIdentifier = id
        paintPicker(choice, p, size: 13)
    }
    func showFacts(_ text: String, _ p: Palette) { write(text, 14, p.faint) }
}
