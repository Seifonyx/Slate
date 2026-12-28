import UIKit

/// In place of the keys: what was copied, and behind the gear the settings with the person's words and phrases.
final class PanelView: UIView, UITableViewDataSource, UITableViewDelegate {
    enum Mode { case clips, settings, words, phrases }
    private enum Row {
        case go(String, String, Mode), toggle(String, String, WritableKeyPath<Options, Bool>)
        case pick(String, String, [String], WritableKeyPath<Options, Int>), facts
    }
    var palette = Palette.night { didSet { paint() } }
    var close: () -> Void = {}
    var insert: (String) -> Void = { _ in }
    var changedOptions: (Options) -> Void = { _ in }
    /// The keys are needed: to search the copies, or for a new word or phrase.
    var write: (Mode) -> Void = { _ in }

    private let clips: Clips, owner: Owner
    private var options = Options(), access = true, facts = ""
    private(set) var mode = Mode.clips
    private var rows = [Clips.Clip](), words = [(word: String, isLeftAlone: Bool)](), phrases = [(short: String, long: String)]()
    private let table = UITableView(frame: .zero, style: .plain), title = UILabel(), empty = UILabel()
    private let back = UIButton(type: .system), gear = UIButton(type: .system), wipe = UIButton(type: .system)
    /// Searching the copies, or adding one to the list.
    private let more = UIButton(type: .system)
    private var sure = false

    init(clips: Clips, owner: Owner) {
        self.clips = clips; self.owner = owner
        super.init(frame: .zero)
        accessibilityIdentifier = "panel"
        table.dataSource = self; table.delegate = self; table.backgroundColor = .clear; table.separatorStyle = .none
        for (id, kind) in [("card", CardCell.self), ("switch", SwitchCell.self), ("pick", PickCell.self)] as [(String, UITableViewCell.Type)] { table.register(kind, forCellReuseIdentifier: id) }
        table.rowHeight = UITableView.automaticDimension; table.estimatedRowHeight = 52; table.sectionHeaderTopPadding = 0
        title.font = .systemFont(ofSize: 16, weight: .semibold); title.textAlignment = .center
        empty.numberOfLines = 0; empty.textAlignment = .center; empty.font = .systemFont(ofSize: 15); empty.accessibilityIdentifier = "panel-empty"
        for (b, id, act) in [(back, "panel-back", #selector(goBack)), (gear, "panel-settings", #selector(openSettings)), (wipe, "panel-clear", #selector(clear)), (more, "panel-more", #selector(goOn))] {
            b.accessibilityIdentifier = id; b.titleLabel?.font = .systemFont(ofSize: 15, weight: .medium); b.addTarget(self, action: act, for: .touchUpInside)
        }
        gear.setImage(symbol("gearshape", 17), for: .normal); gear.accessibilityLabel = "Settings"
        for v in [table, empty, title, back, gear, wipe, more] { addSubview(v) }
    }
    required init?(coder: NSCoder) { nil }

    func open(_ mode: Mode, options: Options, access: Bool, facts: String) {
        self.options = options; self.access = access; self.facts = facts
        go(mode)
    }

    private func go(_ m: Mode) { mode = m; sure = false; refresh(); if table.numberOfRows(inSection: 0) > 0 { table.scrollToRow(at: IndexPath(row: 0, section: 0), at: .top, animated: false) } }

    func refresh() {
        clips.tidy(now: Date()); rows = clips.listed; words = owner.mine; phrases = owner.phrases
        let inList = mode == .words || mode == .phrases
        title.text = ["Clipboard", "Settings", "Your words", "Quick phrases"][mode == .clips ? 0 : mode == .settings ? 1 : mode == .words ? 2 : 3]
        back.setTitle(mode == .clips ? "ABC" : mode == .settings ? "Clipboard" : "Settings", for: .normal)
        gear.isHidden = mode != .clips
        more.isHidden = !(inList || mode == .clips && access && !rows.isEmpty)
        more.setImage(symbol(inList ? "plus" : "magnifyingglass", inList ? 18 : 16, .medium), for: .normal)
        more.accessibilityLabel = inList ? "Add" : "Search"
        wipe.isHidden = mode == .clips ? !rows.contains { !$0.pinned } : mode == .words ? words.isEmpty : true
        wipe.setTitle(sure ? "Really?" : mode == .clips ? "Clear" : "Forget all", for: .normal)
        let some = mode == .clips ? access && !rows.isEmpty : mode == .words ? !words.isEmpty : mode == .phrases ? !phrases.isEmpty : true
        empty.isHidden = some
        switch mode {
        case .clips:
            empty.text = !access
                ? "To keep what you copy, turn on Allow Full Access for this keyboard:\nSettings, General, Keyboard, Keyboards.\n\nWhat you type and copy never leaves this iPhone."
                : "Copy a message and it waits here.\n\nIf iOS asks each time, choose Allow under\nSettings, Apps, Tandem, Paste from Other Apps."
        case .words: empty.text = "Words you use often show up here by themselves.\n\nTap + to add one now, a name for example. It is never corrected."
        default: empty.text = "Type something short and get something long.\n\nTap + and write adr, then your address. From then on, adr and a space writes it out."
        }
        table.isHidden = !some
        table.reloadData(); setNeedsLayout(); paint()
    }

    private func paint() {
        backgroundColor = palette.ground ?? palette.back
        title.textColor = palette.ink; empty.textColor = palette.faint
        for b in [back, gear, wipe, more] { b.tintColor = palette.ink }
        wipe.tintColor = sure ? .systemRed : palette.faint
        table.indicatorStyle = palette.back == Palette.night.back ? .white : .black
        table.reloadData()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let h: CGFloat = 44, w = bounds.width
        back.frame = CGRect(x: 6, y: 0, width: 88, height: h); title.frame = CGRect(x: 100, y: 0, width: w - 200, height: h)
        gear.frame = CGRect(x: w - 48, y: 0, width: 44, height: h)
        more.frame = gear.isHidden ? gear.frame : gear.frame.offsetBy(dx: -44, dy: 0)
        wipe.frame = gear.isHidden ? CGRect(x: more.frame.minX - 84, y: 0, width: 84, height: h) : CGRect(x: more.frame.minX - 60, y: 0, width: 60, height: h)
        table.frame = CGRect(x: 0, y: h, width: w, height: bounds.height - h)
        empty.frame = table.frame.insetBy(dx: 24, dy: 10)
    }

    @objc private func goBack() { switch mode { case .clips: close(); case .settings: go(.clips); default: go(.settings) } }
    @objc private func openSettings() { go(.settings) }
    @objc private func goOn() { write(mode) }
    @objc private func clear() {
        if !sure { sure = true; refresh(); return }
        sure = false
        if mode == .clips { clips.clear() } else { owner.forgetEverything() }
        refresh()
    }

    // MARK: The list

    private let settings: [Row] = [
        .go("Your words", "go-words", .words), .go("Quick phrases", "go-phrases", .phrases),
        .toggle("Autocorrect English", "set-correct", \.correct), .toggle("Franko suggestions", "set-franko", \.franko),
        .toggle("Swipe typing", "set-swipe", \.swipe), .toggle("Emoji suggestions", "set-emoji", \.emoji),
        .toggle("Full stop on two spaces", "set-stop", \.fullStop), .pick("Key height", "set-height", ["Low", "Normal", "High"], \.height),
        .toggle("Key sounds", "set-sound", \.sound), .toggle("Vibration", "set-tap", \.tap), .pick("Vibration strength", "set-strength", ["Light", "Normal", "Strong"], \.strength), .facts]

    func tableView(_ t: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch mode { case .clips: return rows.count; case .settings: return settings.count; case .words: return words.count; case .phrases: return phrases.count }
    }

    func tableView(_ t: UITableView, cellForRowAt at: IndexPath) -> UITableViewCell {
        if mode != .settings {
            let cell = t.dequeueReusableCell(withIdentifier: "card", for: at) as! CardCell
            switch mode {
            case .clips:
                let c = rows[at.row], kind = Clips.kind(c.text), whole = c.text.trimmingCharacters(in: .whitespacesAndNewlines)
                let icon = [Clips.Kind.link: "link", .code: "number", .mail: "envelope", .phone: "phone"][kind]
                let code = Clips.code(in: whole).flatMap { $0 == whole ? nil : $0 }
                cell.show(whole, under: nil, icon: icon, code: code, button: c.pinned ? "pin.fill" : "pin", c.pinned ? "Unpin" : "Pin", isStrong: c.pinned, palette)
                cell.act = { [weak self] in self?.clips.pin(c.text); self?.refresh() }
                cell.take = { [weak self] in if let code { self?.insert(code) } }
                cell.accessibilityIdentifier = "clip-\(at.row)"
            case .words:
                let w = words[at.row]
                cell.show(w.word, under: w.isLeftAlone ? "Stays as you type it" : nil, button: "xmark", "Forget \(w.word)", palette)
                cell.act = { [weak self] in self?.owner.forget(w.word); self?.owner.save(); self?.refresh() }
                cell.accessibilityIdentifier = "word-\(at.row)"
            default:
                let p = phrases[at.row]
                cell.show(p.short, under: p.long, button: "xmark", "Remove \(p.short)", palette)
                cell.act = { [weak self] in self?.owner.setPhrase(p.short, nil); self?.refresh() }
                cell.accessibilityIdentifier = "phrase-\(at.row)"
            }
            return cell
        }
        switch settings[at.row] {
        case .go(let name, let id, let to):
            let cell = t.dequeueReusableCell(withIdentifier: "switch", for: at) as! SwitchCell
            cell.show(name, .page(to == .words ? words.count : phrases.count), palette, id) { _ in }
            return cell
        case .toggle(let name, let id, let path):
            let cell = t.dequeueReusableCell(withIdentifier: "switch", for: at) as! SwitchCell
            cell.show(name, .toggle(options[keyPath: path]), palette, id) { [weak self] on in
                guard let self else { return }
                self.options[keyPath: path] = on; self.changedOptions(self.options)
            }
            return cell
        case .pick(let name, let id, let names, let path):
            let cell = t.dequeueReusableCell(withIdentifier: "pick", for: at) as! PickCell
            cell.show(name, names, options[keyPath: path], palette, id) { [weak self] n in
                guard let self else { return }
                self.options[keyPath: path] = n; self.changedOptions(self.options)
            }
            return cell
        case .facts:
            let cell = t.dequeueReusableCell(withIdentifier: "switch", for: at) as! SwitchCell
            cell.show(facts, .small, palette, "facts") { _ in }
            return cell
        }
    }

    func tableView(_ t: UITableView, didSelectRowAt at: IndexPath) {
        t.deselectRow(at: at, animated: false)
        if mode == .clips, rows.indices.contains(at.row) { insert(rows[at.row].text) }
        if mode == .settings, case .go(_, _, let to) = settings[at.row] { go(to) }
    }

    func tableView(_ t: UITableView, trailingSwipeActionsConfigurationForRowAt at: IndexPath) -> UISwipeActionsConfiguration? {
        guard mode == .clips, rows.indices.contains(at.row) else { return nil }
        let text = rows[at.row].text
        return UISwipeActionsConfiguration(actions: [UIContextualAction(style: .destructive, title: "Delete") { [weak self] _, _, done in
            self?.clips.remove(text); done(true); self?.refresh()
        }])
    }
}

/// A copy, a word or a phrase, with a button at its end.
private final class CardCell: UITableViewCell {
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

private final class SwitchCell: UITableViewCell {
    enum End { case toggle(Bool), page(Int), small }
    private let toggle = UISwitch(), arrow = UIButton(type: .system)
    private var act: (Bool) -> Void = { _ in }
    override init(style: CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear; selectionStyle = .none
        toggle.addAction(UIAction { [weak self] _ in guard let self else { return }; self.act(self.toggle.isOn) }, for: .valueChanged)
        arrow.isUserInteractionEnabled = false; arrow.semanticContentAttribute = .forceRightToLeft; arrow.titleLabel?.font = .systemFont(ofSize: 15)
    }
    required init?(coder: NSCoder) { nil }
    func show(_ name: String, _ end: End, _ p: Palette, _ id: String, act: @escaping (Bool) -> Void) {
        self.act = act
        textLabel?.text = name; textLabel?.numberOfLines = 0
        textLabel?.font = .systemFont(ofSize: 16); textLabel?.textColor = p.ink; accessibilityIdentifier = nil
        switch end {
        case .toggle(let on): accessoryView = toggle; toggle.isOn = on; toggle.onTintColor = p.accent; toggle.accessibilityIdentifier = id
        case .page(let n):
            arrow.setTitle(n == 0 ? "" : "\(n) ", for: .normal); arrow.setImage(symbol("chevron.right", 12, .semibold), for: .normal); arrow.tintColor = p.faint
            arrow.sizeToFit(); accessoryView = arrow; accessibilityIdentifier = id
        case .small: accessoryView = nil; textLabel?.font = .systemFont(ofSize: 13); textLabel?.textColor = p.faint
        }
    }
}

/// One of three.
private final class PickCell: UITableViewCell {
    private let pick = UISegmentedControl()
    private var act: (Int) -> Void = { _ in }
    override init(style: CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear; selectionStyle = .none
        pick.addAction(UIAction { [weak self] _ in guard let self else { return }; self.act(self.pick.selectedSegmentIndex) }, for: .valueChanged)
    }
    required init?(coder: NSCoder) { nil }
    func show(_ name: String, _ names: [String], _ at: Int, _ p: Palette, _ id: String, act: @escaping (Int) -> Void) {
        self.act = act
        textLabel?.text = name; textLabel?.font = .systemFont(ofSize: 16); textLabel?.textColor = p.ink; textLabel?.adjustsFontSizeToFitWidth = true; textLabel?.minimumScaleFactor = 0.8
        pick.removeAllSegments(); for (i, n) in names.enumerated() { pick.insertSegment(withTitle: n, at: i, animated: false) }
        pick.selectedSegmentIndex = at; pick.accessibilityIdentifier = id
        pick.backgroundColor = p.side; pick.selectedSegmentTintColor = p.accent
        pick.setTitleTextAttributes([.foregroundColor: p.ink, .font: UIFont.systemFont(ofSize: 13)], for: .normal)
        pick.setTitleTextAttributes([.foregroundColor: p.onAccent, .font: UIFont.systemFont(ofSize: 13, weight: .medium)], for: .selected)
        pick.frame = CGRect(x: 0, y: 0, width: 192, height: 32); accessoryView = pick
    }
}
