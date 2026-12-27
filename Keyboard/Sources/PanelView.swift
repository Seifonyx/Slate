import UIKit

/// In place of the keys: what was copied, and behind the gear the settings.
final class PanelView: UIView, UITableViewDataSource, UITableViewDelegate {
    enum Mode { case clips, settings }
    var palette = Palette.night { didSet { paint() } }
    var close: () -> Void = {}
    var insert: (String) -> Void = { _ in }
    var changedOptions: (Options) -> Void = { _ in }
    var forget: () -> Void = {}

    private let clips: Clips
    private var options = Options(), access = true, facts = "", learned = 0
    private(set) var mode = Mode.clips
    private var rows = [Clips.Clip]()
    private let table = UITableView(frame: .zero, style: .plain), title = UILabel(), empty = UILabel()
    private let back = UIButton(type: .system), gear = UIButton(type: .system), wipe = UIButton(type: .system)
    private var sure = false

    init(clips: Clips) {
        self.clips = clips
        super.init(frame: .zero)
        accessibilityIdentifier = "panel"
        table.dataSource = self; table.delegate = self; table.backgroundColor = .clear; table.separatorStyle = .none
        table.register(ClipCell.self, forCellReuseIdentifier: "clip"); table.register(SwitchCell.self, forCellReuseIdentifier: "switch")
        table.rowHeight = UITableView.automaticDimension; table.estimatedRowHeight = 52; table.sectionHeaderTopPadding = 0
        title.font = .systemFont(ofSize: 16, weight: .semibold); title.textAlignment = .center
        empty.numberOfLines = 0; empty.textAlignment = .center; empty.font = .systemFont(ofSize: 15); empty.accessibilityIdentifier = "panel-empty"
        for (b, id, act) in [(back, "panel-back", #selector(goBack)), (gear, "panel-settings", #selector(openSettings)), (wipe, "panel-clear", #selector(clear))] {
            b.accessibilityIdentifier = id; b.titleLabel?.font = .systemFont(ofSize: 15, weight: .medium); b.addTarget(self, action: act, for: .touchUpInside)
        }
        gear.setImage(symbol("gearshape", 17), for: .normal); gear.accessibilityLabel = "Settings"
        for v in [table, empty, title, back, gear, wipe] { addSubview(v) }
    }
    required init?(coder: NSCoder) { nil }

    func open(options: Options, access: Bool, learned: Int, facts: String) {
        self.options = options; self.access = access; self.learned = learned; self.facts = facts
        mode = .clips; sure = false; refresh()
    }

    func refresh() {
        clips.tidy(now: Date()); rows = clips.listed
        let list = mode == .clips
        title.text = list ? "Clipboard" : "Settings"
        back.setTitle(list ? "ABC" : "Clipboard", for: .normal)
        gear.isHidden = !list
        wipe.isHidden = list && !rows.contains { !$0.pinned } || !list && learned == 0
        wipe.setTitle(sure ? "Really?" : list ? "Clear" : "Forget words", for: .normal)
        empty.isHidden = !list || (access && !rows.isEmpty)
        empty.text = !access
            ? "To keep what you copy, turn on Allow Full Access for this keyboard:\nSettings, General, Keyboard, Keyboards.\n\nWhat you type and copy never leaves this iPhone."
            : "Copy a message and it waits here.\n\nIf iOS asks each time, choose Allow under\nSettings, Apps, Tandem, Paste from Other Apps."
        table.isHidden = list && !empty.isHidden
        table.reloadData(); setNeedsLayout(); paint()
    }

    private func paint() {
        backgroundColor = palette.ground ?? palette.back
        title.textColor = palette.ink; empty.textColor = palette.faint
        for b in [back, gear, wipe] { b.tintColor = palette.ink }
        wipe.tintColor = sure ? .systemRed : palette.faint
        table.indicatorStyle = palette.back == Palette.night.back ? .white : .black
        table.reloadData()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let h: CGFloat = 44
        back.frame = CGRect(x: 6, y: 0, width: 88, height: h); title.frame = CGRect(x: 100, y: 0, width: bounds.width - 200, height: h)
        gear.frame = CGRect(x: bounds.width - 48, y: 0, width: 44, height: h)
        wipe.frame = gear.isHidden ? CGRect(x: bounds.width - 118, y: 0, width: 112, height: h) : CGRect(x: bounds.width - 118, y: 0, width: 70, height: h)
        table.frame = CGRect(x: 0, y: h, width: bounds.width, height: bounds.height - h)
        empty.frame = table.frame.insetBy(dx: 24, dy: 10)
    }

    @objc private func goBack() { if mode == .settings { mode = .clips; sure = false; refresh() } else { close() } }
    @objc private func openSettings() { mode = .settings; sure = false; refresh() }
    @objc private func clear() {
        if !sure { sure = true; refresh(); return }
        sure = false
        if mode == .clips { clips.clear() } else { learned = 0; forget() }
        refresh()
    }

    // MARK: The list

    private var switches: [(String, String, WritableKeyPath<Options, Bool>)] {
        [("Autocorrect English", "set-correct", \.correct), ("Swipe typing", "set-swipe", \.swipe), ("Emoji suggestions", "set-emoji", \.emoji), ("Full stop on two spaces", "set-stop", \.fullStop), ("Key sounds", "set-sound", \.sound), ("Vibration", "set-tap", \.tap)]
    }

    func tableView(_ t: UITableView, numberOfRowsInSection section: Int) -> Int { mode == .clips ? rows.count : switches.count + 1 }

    func tableView(_ t: UITableView, cellForRowAt at: IndexPath) -> UITableViewCell {
        if mode == .clips {
            let cell = t.dequeueReusableCell(withIdentifier: "clip", for: at) as! ClipCell
            let c = rows[at.row]
            cell.show(c, palette) { [weak self] in self?.clips.pin(c.text); self?.refresh() }
            cell.accessibilityIdentifier = "clip-\(at.row)"
            return cell
        }
        let cell = t.dequeueReusableCell(withIdentifier: "switch", for: at) as! SwitchCell
        if at.row < switches.count {
            let (name, id, path) = switches[at.row]
            cell.show(name, options[keyPath: path], palette, id) { [weak self] on in
                guard let self else { return }
                self.options[keyPath: path] = on; self.changedOptions(self.options)
            }
        } else { cell.show(facts, nil, palette, "facts") { _ in } }
        return cell
    }

    func tableView(_ t: UITableView, didSelectRowAt at: IndexPath) {
        t.deselectRow(at: at, animated: false)
        if mode == .clips, rows.indices.contains(at.row) { insert(rows[at.row].text) }
    }

    func tableView(_ t: UITableView, trailingSwipeActionsConfigurationForRowAt at: IndexPath) -> UISwipeActionsConfiguration? {
        guard mode == .clips, rows.indices.contains(at.row) else { return nil }
        let text = rows[at.row].text
        return UISwipeActionsConfiguration(actions: [UIContextualAction(style: .destructive, title: "Delete") { [weak self] _, _, done in
            self?.clips.remove(text); done(true); self?.refresh()
        }])
    }
}

private final class ClipCell: UITableViewCell {
    private let card = UIView(), text = UILabel(), pin = UIButton(type: .system)
    private var act: () -> Void = {}

    override init(style: CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear; selectionStyle = .none
        card.layer.cornerRadius = 9; card.layer.cornerCurve = .continuous
        text.numberOfLines = 2; text.font = .systemFont(ofSize: 15)
        pin.accessibilityLabel = "Pin"; pin.accessibilityIdentifier = "pin"
        pin.addAction(UIAction { [weak self] _ in self?.act() }, for: .touchUpInside)
        for v in [card, text, pin] { v.translatesAutoresizingMaskIntoConstraints = false; contentView.addSubview(v) }
        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 3), card.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -3),
            card.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 8), card.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -8),
            text.topAnchor.constraint(equalTo: card.topAnchor, constant: 11), text.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -11),
            text.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12), text.trailingAnchor.constraint(equalTo: pin.leadingAnchor, constant: -4),
            pin.trailingAnchor.constraint(equalTo: card.trailingAnchor), pin.topAnchor.constraint(equalTo: card.topAnchor), pin.bottomAnchor.constraint(equalTo: card.bottomAnchor),
            pin.widthAnchor.constraint(equalToConstant: 44),
        ])
    }
    required init?(coder: NSCoder) { nil }

    func show(_ c: Clips.Clip, _ p: Palette, act: @escaping () -> Void) {
        self.act = act
        text.text = c.text.trimmingCharacters(in: .whitespacesAndNewlines); text.textColor = p.ink; card.backgroundColor = p.key
        pin.setImage(symbol(c.pinned ? "pin.fill" : "pin", 14), for: .normal); pin.tintColor = c.pinned ? p.ink : p.faint
    }
    override func setHighlighted(_ h: Bool, animated: Bool) { card.alpha = h ? 0.6 : 1 }
}

private final class SwitchCell: UITableViewCell {
    private let toggle = UISwitch()
    private var act: (Bool) -> Void = { _ in }
    override init(style: CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear; selectionStyle = .none
        toggle.addAction(UIAction { [weak self] _ in guard let self else { return }; self.act(self.toggle.isOn) }, for: .valueChanged)
    }
    required init?(coder: NSCoder) { nil }
    func show(_ name: String, _ on: Bool?, _ p: Palette, _ id: String, act: @escaping (Bool) -> Void) {
        self.act = act
        textLabel?.text = name; textLabel?.numberOfLines = 0
        textLabel?.font = .systemFont(ofSize: on == nil ? 13 : 16); textLabel?.textColor = on == nil ? p.faint : p.ink
        accessoryView = on == nil ? nil : toggle; toggle.isOn = on ?? false; toggle.onTintColor = p.accent; toggle.accessibilityIdentifier = id
    }
}
