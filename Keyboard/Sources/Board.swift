import os
import UIKit

/// The whole keyboard: bar, keys and clipboard. The extension puts it on the screen, and the test app does too.
final class Board: UIView, KeysViewDelegate {
    let typist: Typist
    var hasAccess = false
    /// Set before `dress`: iOS's own tray shows behind the keys.
    var onTray = false { didSet { isDark = nil } }
    /// Return was pressed in a field where it does something else than a new line.
    var enter: () -> Void = {}

    private let owner: Owner, clips: Clips, diary: Diary
    private let bar = BarView(), pad = KeysView(), panel: PanelView
    private let find = FindView()
    private var emoji: EmojiView?, book: Emoji?
    /// The keys write into the keyboard itself: what for, and what is written so far.
    private enum Ask { case emoji, clips, word, phrase, meaning(String) }
    private var ask: Ask?, asked = "", enterName = ("return", false)
    private var tap = UIImpactFeedbackGenerator(style: .light)
    /// The keys were made higher or lower.
    var resized: () -> Void = {}
    private let store: UserDefaults
    private var look = Palette.night
    private var watch: Timer?, new: String?, newAt = Date.distantPast
    private let born = Date()
    private var isShown = false, isDark: Bool?, ticks = 0
    private static let log = Logger(subsystem: "io.github.seifonyx.keyboard", category: "tally")

    static func height(landscape: Bool, step: Int = 1) -> CGFloat { landscape ? [190, 204, 218][step] : [266, 292, 322][step] }
    func height(landscape: Bool) -> CGFloat { Self.height(landscape: landscape, step: typist.options.height) }

    /// `folder`: where the learned words and the copies are kept.
    init?(folder: URL, store: UserDefaults = .standard) {
        guard let kept = Kept.get(folder) else { return nil }
        owner = kept.owner; clips = kept.clips; diary = Diary(store: store)
        typist = Typist(brain: kept.brain)
        panel = PanelView(clips: clips, owner: kept.owner)
        self.store = store
        super.init(frame: CGRect(x: 0, y: 0, width: 390, height: Board.height(landscape: false)))
        Kept.boards += 1
        if let d = store.data(forKey: "options"), let o = try? JSONDecoder().decode(Options.self, from: d) { typist.options = o }
        for v in [bar, find, pad, panel] { addSubview(v) }
        panel.isHidden = true; find.isHidden = true
        pad.delegate = self; pad.stage = self
        typist.changed = { [weak self] in self?.show() }
        bar.chosen = { [weak self] in self?.click(); self?.typist.choose($0) }
        bar.openClips = { [weak self] in self?.click(); self?.openPanel() }
        bar.pasteNew = { [weak self] in
            guard let self, let n = self.new else { return }
            self.click(); self.new = nil; self.typist.paste(n)
        }
        book = kept.book; typist.emoji = book
        typist.used = { [weak self] in self?.remember($0) }
        find.close = { [weak self] in self?.click(); self?.leaveAsk() }
        find.save = { [weak self] in self?.click(); self?.keep() }
        find.pick = { [weak self] e in self?.click(); self?.picked(e) }
        panel.close = { [weak self] in self?.closePanel() }
        panel.insert = { [weak self] text in
            guard let self else { return }
            self.click(); self.new = nil; self.typist.paste(text); self.closePanel()
        }
        panel.changedOptions = { [weak self] o in
            guard let self else { return }
            let old = self.typist.options
            self.typist.options = o
            if o.height != old.height { self.resized() }
            if o.strength != old.strength { self.setTap(); self.tap.impactOccurred(intensity: self.force) }
            if let d = try? JSONEncoder().encode(o) { self.store.set(d, forKey: "options") }
            self.typist.arrived()
        }
        panel.write = { [weak self] in
            self?.click(); self?.panel.isHidden = true
            self?.begin($0 == .words ? .word : $0 == .phrases ? .phrase : .clips)
        }
        setTap()
        dress(dark: true)
        // ready before the first swipe, and out of the way of the first key
        let brain = typist.brain
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { brain.warmUpAside() }
    }
    required init?(coder: NSCoder) { nil }
    deinit { watch?.invalidate(); Kept.boards -= 1 }

    func dress(dark: Bool) {
        // asked at every letter, and painting all keys takes a moment
        if isDark == dark { return }
        isDark = dark
        var p = dark ? Palette.night : .day
        // not quite clear: iOS lets touches fall through what is, and the gaps between the keys would be dead
        if onTray { p.ground = UIColor(white: dark ? 0 : 1, alpha: 0.02) }
        look = p
        backgroundColor = p.ground ?? p.back; bar.palette = p; pad.palette = p; panel.palette = p
    }

    /// What the text field wants on the return key.
    func enterKey(_ name: String, strong: Bool) {
        enterName = (name, strong)
        if ask == nil { pad.enter = name; pad.enterStrong = strong }
    }

    var globe: Bool { get { pad.globe } set { pad.globe = newValue } }
    var globeFrame: CGRect? { pad.globeFrame.map { pad.convert($0, to: self) } }

    override func layoutSubviews() {
        super.layoutSubviews()
        let h: CGFloat = bounds.height > 250 ? 46 : 38
        bar.frame = CGRect(x: 0, y: 0, width: bounds.width, height: h)
        pad.frame = CGRect(x: 0, y: h, width: bounds.width, height: bounds.height - h - 2)
        panel.frame = bounds; find.frame = bar.frame; emoji?.frame = bounds
    }

    /// Nothing may show through what has taken the place of the keys.
    private func uncover() {
        let covered = !panel.isHidden || emoji != nil
        pad.isHidden = covered; bar.isHidden = covered || ask != nil; find.isHidden = covered || ask == nil
    }

    private func show() {
        if ask != nil { return }
        pad.shift = typist.shift; pad.swipes = typist.options.swipe && !typist.field.exact
        let word = typist.choices.contains { $0.kind != .next }
        if new != nil, word || Date().timeIntervalSince(newAt) > 180 { new = nil }
        bar.show(typist.choices, new: new)
    }

    // MARK: Coming and going

    func appeared() {
        isShown = true; take(); clips.wake()
        pad.symbols = false; closeEmoji(); endSearch(); closePanel()
        typist.opened(); lookAtClipboard()
        watch?.invalidate()
        let t = Timer(timeInterval: 0.8, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common); watch = t
        if diary.opened(Board.memory()) { note("the one before ended while it was open, at \(diary.ends.mb) MB") }
        note("opened, \(Kept.boards) at once, ready in \(Int(Date().timeIntervalSince(born) * 1000)) ms")
        // proof that there is something to see, and a second try if there isn't
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.lookAtItself() }
    }

    private func lookAtItself() {
        guard isShown else { return }
        if pad.isDrawn, bounds.height > 150, window != nil { return }
        note("nothing to see: \(Int(bounds.width))x\(Int(bounds.height)), keys \(pad.isDrawn), on screen \(window != nil)")
        superview?.setNeedsUpdateConstraints(); superview?.setNeedsLayout(); setNeedsLayout(); pad.setNeedsLayout()
        superview?.layoutIfNeeded(); layoutIfNeeded(); uncover()
    }

    /// The one that was opened last. One left behind by a closed app would take a new copy before it can be offered.
    private static weak var current: Board?
    /// This one is used now: its counts go on from those of the one before, which may still be there.
    private func take() {
        guard Board.current !== self else { return }
        Board.current?.save(); Board.current = self
        if let d = store.data(forKey: "tally"), let t = try? JSONDecoder().decode(Typist.Tally.self, from: d) { typist.tally = t }
    }

    private func tick() {
        guard Board.current === self else { return }
        lookAtClipboard(); ticks += 1
        if ticks % 4 == 0 { diary.still(Board.memory()) }
    }

    func left() {
        isShown = false
        // one left behind by a closed app goes later than the next one comes, and its counts are old by then
        let isLast = Board.current === self
        if isLast || Board.current == nil { diary.closed() }
        watch?.invalidate(); watch = nil; closeEmoji(); endSearch()
        pad.letGo(); if isLast { save() } else { owner.save() }; note("closed")
    }

    func save() {
        owner.save()
        if let d = try? JSONEncoder().encode(typist.tally) { store.set(d, forKey: "tally") }
    }

    /// iOS is short of memory: the emoji and what swiping needs can go. Both come back when they are used.
    func tight() { closeEmoji(); typist.brain.coolDown(); note("low memory") }

    // MARK: Emoji

    private var recent: [String] {
        get { store.stringArray(forKey: "recent emoji") ?? [] }
        set { store.set(newValue, forKey: "recent emoji") }
    }
    private func remember(_ e: String) { recent = Array(([e] + recent.filter { $0 != e }).prefix(24)) }

    private func openEmoji() {
        guard emoji == nil, let book else { return }
        let v = EmojiView(book: book, recent: recent, palette: look)
        v.pick = { [weak self] in self?.typist.put($0) }
        v.press = { [weak self] in self?.click() }
        v.close = { [weak self] in self?.closeEmoji() }
        v.delete = { [weak self] in self?.typist.delete() }
        v.search = { [weak self] in self?.closeEmoji(); self?.begin(.emoji) }
        v.frame = bounds; addSubview(v); emoji = v; uncover()
    }
    private func closeEmoji() { emoji?.removeFromSuperview(); emoji = nil; uncover() }

    // MARK: Writing into the keyboard itself

    private func begin(_ a: Ask) {
        ask = a; pad.swipes = false; pad.symbols = false; pad.shift = .off
        switch a {
        case .emoji, .clips: break
        case .word, .meaning: pad.enter = "save"; pad.enterStrong = true
        case .phrase: pad.enter = "next"; pad.enterStrong = true
        }
        uncover(); search("")
    }

    private func search(_ text: String) {
        guard let ask else { return }
        asked = text
        var l = FindView.Line(text: text)
        switch ask {
        case .emoji:
            l.hint = "Search"; l.isEmoji = true; l.found = text.isEmpty ? recent : book?.find(text) ?? []
            l.none = text.isEmpty ? "love, pizza, mabrook" : "Nothing found"
        case .clips: l.hint = "Search"; l.found = clips.find(text).map(\.text); l.none = "Nothing found"
        case .word: l.hint = "A word or a name"; l.saves = !text.isEmpty
        case .phrase: l.hint = "Something short, like adr"
        // often it is something that was copied
        case .meaning(let short): l.hint = "\(short) stands for"; l.saves = !text.isEmpty; if text.isEmpty { l.found = clips.listed.prefix(6).map(\.text) }
        }
        find.show(l, look)
    }

    private func picked(_ s: String) {
        guard let ask else { return }
        switch ask {
        case .emoji: endSearch(); typist.put(s)
        case .clips: endSearch(); new = nil; typist.paste(s)
        case .meaning(let short): owner.setPhrase(short, s); leaveAsk()
        case .word, .phrase: break
        }
    }

    /// Return, or Save.
    private func keep() {
        guard let ask else { return }
        switch ask {
        case .emoji: if let e = book?.find(asked).first { picked(e) } else { endSearch() }
        case .clips: if !asked.isEmpty, let c = clips.find(asked).first { picked(c.text) } else { leaveAsk() }
        case .word: owner.add(asked); leaveAsk()
        case .phrase: if asked.isEmpty { leaveAsk() } else { begin(.meaning(asked)) }
        case .meaning(let short): owner.setPhrase(short, asked.trimmingCharacters(in: .whitespaces)); leaveAsk()
        }
    }

    /// Back to where it was asked from.
    private func leaveAsk() {
        let from = ask
        endSearch()
        switch from {
        case .clips: openPanel(.clips)
        case .word: openPanel(.words)
        case .phrase, .meaning: openPanel(.phrases)
        default: break
        }
    }

    private func endSearch() {
        guard ask != nil else { return }
        ask = nil; asked = ""; pad.symbols = false; (pad.enter, pad.enterStrong) = enterName; uncover()
        typist.arrived()
    }

    /// Numbers only. What is typed or copied never gets into a log.
    private func note(_ what: String) {
        let t = typist.tally, mb = Board.memory()
        Self.log.notice("\(what, privacy: .public): \(mb, privacy: .public) MB, \(t.words, privacy: .public) words, \(t.fixed, privacy: .public) corrected, \(t.takenBack, privacy: .public) taken back, \(t.aimed, privacy: .public) aimed, \(self.clips.all.count, privacy: .public) copies, full access \(self.hasAccess, privacy: .public)")
    }

    static func memory() -> Int {
        var info = task_vm_info_data_t(), n = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let ok = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &n) } }
        return ok == KERN_SUCCESS ? Int(info.phys_footprint / 1_048_576) : 0
    }

    // MARK: The clipboard

    private var reading = false

    /// iOS tells how often the clipboard has changed without asking anyone. Its text is read once for each change.
    private func lookAtClipboard() {
        guard hasAccess, !reading else { return }
        let last = store.integer(forKey: "clipboard"); reading = true
        // all of it aside: another process answers, and the keys don't wait for it
        DispatchQueue.global(qos: .userInitiated).async { [weak self, store] in
            let b = UIPasteboard.general, count = b.changeCount
            guard count != last else { DispatchQueue.main.async { self?.reading = false }; return }
            store.set(count, forKey: "clipboard")
            // password managers mark what nobody should keep
            let secret = b.types.contains { $0.hasPrefix("org.nspasteboard.Concealed") || $0.hasPrefix("org.nspasteboard.Transient") }
            let text = secret || !b.hasStrings ? nil : b.string
            DispatchQueue.main.async {
                guard let self else { return }
                self.reading = false
                guard let text, self.clips.add(text) else { return }
                self.new = text; self.newAt = Date(); self.show()
                if !self.panel.isHidden { self.panel.refresh() }
            }
        }
    }

    private func openPanel(_ tab: PanelView.Tab = .clips) {
        let t = typist.tally
        let version = Bundle(for: Board.self).object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        panel.open(tab, options: typist.options, access: hasAccess, facts: [
            "Slate \(version). Nothing you type or copy leaves this iPhone.",
            "\(t.words) words typed, \(t.fixed) corrected, \(t.takenBack) taken back, \(owner.wordCount) learned.",
            "\(t.aimed) touches between two keys went to the likelier one. \(Board.memory()) MB in use\(diary.ends.times == 0 ? "" : ", ended while open \(diary.ends.times)x, last at \(diary.ends.mb) MB"). \(diary.starts)"])
        panel.isHidden = false; bringSubviewToFront(panel); uncover()
    }

    func closePanel() { panel.isHidden = true; uncover(); typist.arrived() }

    // MARK: Keys

    private var force: CGFloat { [0.45, 0.6, 1][typist.options.strength] }
    private func setTap() { tap = UIImpactFeedbackGenerator(style: typist.options.strength == 2 ? .medium : .light) }

    private func click() {
        if typist.options.sound { UIDevice.current.playInputClick() }
        if typist.options.tap, hasAccess { tap.impactOccurred(intensity: force); tap.prepare() }
    }

    func keysDown(_ key: Key) { take(); click() }

    /// Where this person's fingers land and which letters are likely now: only for writing into a text, and only the letters' page.
    func keysAim() -> (lean: [UInt8: Touch], odds: [UInt8: Float])? {
        guard ask == nil, typist.options.aim, let odds = typist.odds else { return nil }
        return (owner.lean, odds)
    }
    func keysAimed() { typist.tally.aimed += 1 }

    func keys(_ view: KeysView, pressed key: Key, touch: Touch?) {
        if let ask {
            switch key {
            case .text(let s):
                var t = pad.shift == .off ? s : s.uppercased()
                // what is typed for a phrase has to be one word
                if case .phrase = ask { t = t.lowercased().filter { $0.isLetter || $0.isNumber } }
                if pad.shift == .on { pad.shift = .off }
                search(asked + t)
            case .space: switch ask { case .word, .phrase: break; default: search(asked + " ") }
            case .symbols: pad.symbols = true
            case .letters: pad.symbols = false
            case .enter: keep()
            case .shift: pad.shift = pad.shift == .off ? .on : .off
            case .emoji: if case .meaning = ask {} else { endSearch(); openEmoji() }
            case .delete, .globe: break
            }
            return
        }
        switch key {
        case .emoji: openEmoji()
        case .text(let s): typist.type(s, touch: touch)
        case .space: typist.space(); pad.symbols = false
        case .enter: typist.type("\n"); enter()
        case .shift: typist.pressShift()
        case .symbols: pad.symbols = true
        case .letters: pad.symbols = false
        case .delete, .globe: break
        }
    }

    func keysDelete(words: Bool) {
        if ask != nil { search(words ? "" : String(asked.dropLast())); return }
        if words { typist.deleteWord() } else { typist.delete() }
    }
    func keysMove(by n: Int) { if ask == nil { typist.move(by: n) } }
    func keysBringBack() { if ask == nil { typist.bringBack() } }
    func keysSwiped(_ path: [Touch]) -> Bool { ask == nil && typist.swipe(path) }
}
