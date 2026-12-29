import UIKit

/// In place of the keys: four tabs that are always there. What was copied, the phrases, the person's words, and the settings.
final class PanelView: UIView, UITableViewDataSource, UITableViewDelegate {
    enum Tab: Int, CaseIterable {
        case clips, phrases, words, settings
        var name: String { ["Copied", "Phrases", "Words", "Settings"][rawValue] }
        var id: String { "tab-" + ["clips", "phrases", "words", "settings"][rawValue] }
    }
    enum Row {
        case clip(Clips.Clip), phrase(String, String), word(String)
        case toggle(String, String, WritableKeyPath<Options, Bool>), pick(String, String, [String], WritableKeyPath<Options, Int>), facts(String)
    }
    /// A group of rows with its name, and what can be done with it.
    struct Section {
        let name: String, rows: [Row]
        var act: Act?, more: Act?
    }
    enum Act { case search, add, clear, forget }

    var palette = Palette.night { didSet { paint(); table.reloadData() } }
    var close: () -> Void = {}
    var insert: (String) -> Void = { _ in }
    var changedOptions: (Options) -> Void = { _ in }
    /// The keys are needed: to search the copies, or for a new word or phrase.
    var write: (Tab) -> Void = { _ in }

    private let clips: Clips, owner: Owner
    private var options = Options(), access = true, facts = [String]()
    private(set) var tab = Tab.clips
    private var sections = [Section]()
    private let table = UITableView(frame: .zero, style: .plain), empty = UILabel(), emptyAdd = UIButton(type: .system)
    private let back = UIButton(type: .system), tabs = UISegmentedControl(items: Tab.allCases.map(\.name))
    /// Clearing asks once more.
    private var sure = false

    init(clips: Clips, owner: Owner) {
        self.clips = clips; self.owner = owner
        super.init(frame: .zero)
        accessibilityIdentifier = "panel"
        table.dataSource = self; table.delegate = self; table.backgroundColor = .clear; table.separatorStyle = .none
        table.register(CardCell.self, forCellReuseIdentifier: "card"); table.register(SettingCell.self, forCellReuseIdentifier: "setting")
        table.rowHeight = UITableView.automaticDimension; table.estimatedRowHeight = 46; table.sectionHeaderTopPadding = 0
        table.contentInset.bottom = 8; table.register(HeadCell.self, forCellReuseIdentifier: "head")
        empty.numberOfLines = 0; empty.textAlignment = .center; empty.accessibilityIdentifier = "panel-empty"
        empty.font = .systemFont(ofSize: 15); empty.adjustsFontSizeToFitWidth = true; empty.minimumScaleFactor = 0.8
        emptyAdd.titleLabel?.font = .systemFont(ofSize: 16, weight: .medium); emptyAdd.layer.cornerRadius = 9; emptyAdd.layer.cornerCurve = .continuous
        emptyAdd.accessibilityIdentifier = "panel-first"; emptyAdd.addAction(UIAction { [weak self] _ in guard let self else { return }; self.write(self.tab) }, for: .touchUpInside)
        back.setTitle("ABC", for: .normal); back.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold); back.accessibilityIdentifier = "panel-back"
        back.accessibilityLabel = "Back to the keys"; back.addAction(UIAction { [weak self] _ in self?.close() }, for: .touchUpInside)
        tabs.accessibilityIdentifier = "panel-tabs"
        tabs.addAction(UIAction { [weak self] _ in guard let self else { return }; self.go(Tab(rawValue: self.tabs.selectedSegmentIndex) ?? .clips) }, for: .valueChanged)
        for v in [table, empty, emptyAdd, back, tabs] { addSubview(v) }
    }
    required init?(coder: NSCoder) { nil }

    func open(_ tab: Tab, options: Options, access: Bool, facts: [String]) {
        self.options = options; self.access = access; self.facts = facts
        go(tab)
    }

    private func go(_ t: Tab) {
        tab = t; sure = false; tabs.selectedSegmentIndex = t.rawValue
        refresh(); table.setContentOffset(.zero, animated: false)
    }

    // MARK: What is in each tab

    private func fill() -> [Section] {
        switch tab {
        case .clips:
            clips.tidy(now: Date())
            guard access else { return [] }
            let all = clips.listed, pinned = all.filter(\.pinned), others = all.filter { !$0.pinned }
            var s = [Section]()
            if !pinned.isEmpty { s.append(Section(name: "Pinned", rows: pinned.map(Row.clip))) }
            if !others.isEmpty { s.append(Section(name: "Last 7 days", rows: others.map(Row.clip), act: .clear)) }
            if !s.isEmpty { s[0].more = .search }
            return s
        case .phrases:
            let p = owner.phrases
            return p.isEmpty ? [] : [Section(name: "Type the short one, get the long one", rows: p.map { .phrase($0.short, $0.long) }, more: .add)]
        case .words:
            let mine = owner.mine
            let groups: [(String, Owner.Mine)] = [("Added by you", .added), ("Learned from your typing", .learned), ("Never corrected", .leftAlone)]
            var s = groups.compactMap { name, kind -> Section? in
                let w = mine.filter { $0.kind == kind }
                return w.isEmpty ? nil : Section(name: name, rows: w.map { .word($0.word) })
            }
            if !s.isEmpty { s[0].more = .add; s[s.count - 1].act = .forget }
            return s
        case .settings:
            var feel: [Row] = [.toggle("Key sounds", "set-sound", \.sound), .toggle("Vibration", "set-tap", \.tap)]
            if options.tap { feel.append(.pick("Strength", "set-strength", ["Light", "Normal", "Strong"], \.strength)) }
            return [
                Section(name: "Correcting", rows: [.toggle("Autocorrect English", "set-correct", \.correct), .toggle("Keys adapt to your fingers", "set-aim", \.aim),
                                                   .toggle("Full stop on two spaces", "set-stop", \.fullStop)]),
                Section(name: "Suggestions", rows: [.toggle("Franko words", "set-franko", \.franko), .toggle("Emoji", "set-emoji", \.emoji)]),
                Section(name: "Keys", rows: [.toggle("Swipe typing", "set-swipe", \.swipe), .pick("Height", "set-height", ["Low", "Normal", "High"], \.height)]),
                Section(name: "Sound and touch", rows: feel),
                Section(name: "About", rows: facts.map(Row.facts))]
        }
    }

    func refresh() {
        sections = fill()
        let some = !sections.isEmpty
        table.isHidden = !some; empty.isHidden = some; emptyAdd.isHidden = some || tab == .clips
        switch tab {
        case .clips:
            empty.text = !access
                ? "To keep what you copy, turn on Allow Full Access for this keyboard:\nSettings, General, Keyboard, Keyboards.\n\nWhat you type and copy never leaves this iPhone."
                : "Copy a message and it waits here.\n\nIf iOS asks each time, choose Allow under\nSettings, Apps, Tandem, Paste from Other Apps."
        case .phrases: empty.text = "Type something short and get something long: adr and a space writes out your address."; emptyAdd.setTitle("Add a phrase", for: .normal)
        default: empty.text = "Words you use often show up here by themselves. Add a name, and it is never corrected but typos in it are."; emptyAdd.setTitle("Add a word", for: .normal)
        }
        table.reloadData(); setNeedsLayout()
    }

    private func act(_ a: Act) {
        switch a {
        case .search, .add: write(tab)
        case .clear, .forget:
            if !sure { sure = true; refresh(); return }
            sure = false
            if a == .clear { clips.clear() } else { owner.forgetEverything() }
            refresh()
        }
    }

    // MARK: How it looks

    private func paint() {
        backgroundColor = palette.ground ?? palette.back
        empty.textColor = palette.faint; back.tintColor = palette.ink
        emptyAdd.backgroundColor = palette.accent; emptyAdd.tintColor = palette.onAccent
        paintPicker(tabs, palette, size: 13)
        table.indicatorStyle = palette.back == Palette.night.back ? .white : .black
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width, h: CGFloat = 46
        back.frame = CGRect(x: 4, y: 0, width: 52, height: h); tabs.frame = CGRect(x: 60, y: 7, width: w - 68, height: 32)
        table.frame = CGRect(x: 0, y: h, width: w, height: bounds.height - h)
        let room = table.frame.insetBy(dx: 28, dy: 8)
        empty.frame = emptyAdd.isHidden ? room : CGRect(x: room.minX, y: room.minY, width: room.width, height: room.height - 52)
        emptyAdd.frame = CGRect(x: bounds.midX - 75, y: room.maxY - 48, width: 150, height: 40)
    }

    // MARK: The list

    func numberOfSections(in t: UITableView) -> Int { sections.count }
    func tableView(_ t: UITableView, numberOfRowsInSection s: Int) -> Int { sections[s].rows.count + 1 }
    func tableView(_ t: UITableView, heightForRowAt at: IndexPath) -> CGFloat { at.row == 0 ? 34 : UITableView.automaticDimension }

    /// The name of a group is its first row. As a header iOS tells of it and its buttons twice, to the tests and to VoiceOver.
    private func headCell(_ t: UITableView, _ s: Int) -> UITableViewCell {
        let cell = t.dequeueReusableCell(withIdentifier: "head") as! HeadCell, g = sections[s]
        var buttons = [SectionHead.Button]()
        for a in [g.act, g.more].compactMap({ $0 }) {
            switch a {
            case .search: buttons.append(.init(symbol: "magnifyingglass", says: "Search", id: "panel-more") { [weak self] in self?.act(a) })
            case .add: buttons.append(.init(symbol: "plus", says: "Add", id: "panel-more") { [weak self] in self?.act(a) })
            case .clear, .forget:
                buttons.append(.init(title: sure ? "Really?" : a == .clear ? "Clear" : "Forget all", isStrong: sure, says: a == .clear ? "Clear the copies" : "Forget all words", id: "panel-clear") { [weak self] in self?.act(a) })
            }
        }
        cell.head.show(g.name, buttons, palette)
        return cell
    }

    func tableView(_ t: UITableView, cellForRowAt at: IndexPath) -> UITableViewCell {
        if at.row == 0 { return headCell(t, at.section) }
        let rows = sections[at.section].rows, index = at.row - 1, row = rows[index]
        // counted through all groups, as the tests and VoiceOver do
        let n = sections[..<at.section].reduce(0) { $0 + $1.rows.count } + index
        switch row {
        case .clip, .phrase, .word:
            let cell = t.dequeueReusableCell(withIdentifier: "card", for: at) as! CardCell
            cell.take = {}
            switch row {
            case .clip(let c):
                let whole = c.text.trimmingCharacters(in: .whitespacesAndNewlines)
                let icon = [Clips.Kind.link: "link", .code: "number", .mail: "envelope", .phone: "phone"][Clips.kind(c.text)]
                let code = Clips.code(in: whole).flatMap { $0 == whole ? nil : $0 }
                cell.show(whole, under: nil, icon: icon, code: code, button: c.pinned ? "pin.fill" : "pin", c.pinned ? "Unpin" : "Pin", isStrong: c.pinned, palette)
                cell.act = { [weak self] in self?.clips.pin(c.text); self?.refresh() }
                cell.take = { [weak self] in if let code { self?.insert(code) } }
                cell.accessibilityIdentifier = "clip-\(n)"
            case .phrase(let short, let long):
                cell.show(short, under: long, button: "xmark", "Remove \(short)", palette)
                cell.act = { [weak self] in self?.owner.setPhrase(short, nil); self?.refresh() }
                cell.accessibilityIdentifier = "phrase-\(n)"
            case .word(let w):
                cell.show(w, under: nil, button: "xmark", "Forget \(w)", palette)
                cell.act = { [weak self] in self?.owner.forget(w); self?.owner.save(); self?.refresh() }
                cell.accessibilityIdentifier = "word-\(n)"
            default: break
            }
            return cell
        case .toggle, .pick, .facts:
            let cell = t.dequeueReusableCell(withIdentifier: "setting", for: at) as! SettingCell
            cell.place(isFirst: index == 0, isLast: index == rows.count - 1, palette)
            switch row {
            case .toggle(let name, let id, let path):
                cell.showToggle(name, options[keyPath: path], id, palette) { [weak self] on in
                    guard let self else { return }
                    self.options[keyPath: path] = on; self.changedOptions(self.options)
                    // the strength is only there while it vibrates
                    if path == \Options.tap { self.refresh() }
                }
            case .pick(let name, let id, let names, let path):
                cell.showPick(name, names, options[keyPath: path], id, palette) { [weak self] i in
                    guard let self else { return }
                    self.options[keyPath: path] = i; self.changedOptions(self.options)
                }
            case .facts(let s): cell.showFacts(s, palette)
            default: break
            }
            return cell
        }
    }

    func tableView(_ t: UITableView, didSelectRowAt at: IndexPath) {
        t.deselectRow(at: at, animated: false)
        if at.row > 0, case .clip(let c) = sections[at.section].rows[at.row - 1] { insert(c.text) }
    }

    func tableView(_ t: UITableView, trailingSwipeActionsConfigurationForRowAt at: IndexPath) -> UISwipeActionsConfiguration? {
        guard at.row > 0, case .clip(let c) = sections[at.section].rows[at.row - 1] else { return nil }
        return UISwipeActionsConfiguration(actions: [UIContextualAction(style: .destructive, title: "Delete") { [weak self] _, _, done in
            self?.clips.remove(c.text); done(true); self?.refresh()
        }])
    }
}
