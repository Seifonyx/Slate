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
    private var emoji: EmojiView?, book: Emoji?, asked: String?
    private let tap = UIImpactFeedbackGenerator(style: .light)
    private let store: UserDefaults
    private var look = Palette.night
    private var watch: Timer?, new: String?, newAt = Date.distantPast
    private let born = Date()
    private var isShown = false, isDark: Bool?, ticks = 0
    private static let log = Logger(subsystem: "io.github.seifonyx.keyboard", category: "tally")

    static func height(landscape: Bool) -> CGFloat { landscape ? 204 : 292 }

    /// `folder`: where the learned words and the copies are kept.
    init?(folder: URL, store: UserDefaults = .standard) {
        guard let kept = Kept.get(folder) else { return nil }
        owner = kept.owner; clips = kept.clips; diary = Diary(store: store)
        typist = Typist(brain: kept.brain)
        panel = PanelView(clips: clips)
        self.store = store
        super.init(frame: CGRect(x: 0, y: 0, width: 390, height: Board.height(landscape: false)))
        Kept.boards += 1
        if let d = store.data(forKey: "options"), let o = try? JSONDecoder().decode(Options.self, from: d) { typist.options = o }
        if let d = store.data(forKey: "tally"), let t = try? JSONDecoder().decode(Typist.Tally.self, from: d) { typist.tally = t }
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
        find.close = { [weak self] in self?.click(); self?.endSearch() }
        find.pick = { [weak self] e in self?.click(); self?.endSearch(); self?.typist.put(e) }
        panel.close = { [weak self] in self?.closePanel() }
        panel.insert = { [weak self] text in
            guard let self else { return }
            self.click(); self.new = nil; self.typist.paste(text); self.closePanel()
        }
        panel.changedOptions = { [weak self] o in
            guard let self else { return }
            self.typist.options = o
            if let d = try? JSONEncoder().encode(o) { self.store.set(d, forKey: "options") }
            self.typist.arrived()
        }
        panel.forget = { [weak self] in self?.owner.forgetEverything() }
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
    func enterKey(_ name: String, strong: Bool) { pad.enter = name; pad.enterStrong = strong }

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
        pad.isHidden = covered; bar.isHidden = covered || asked != nil; find.isHidden = covered || asked == nil
    }

    private func show() {
        if asked != nil { return }
        pad.shift = typist.shift; pad.swipes = typist.options.swipe && !typist.field.exact
        let word = typist.choices.contains { $0.kind != .next }
        if new != nil, word || Date().timeIntervalSince(newAt) > 180 { new = nil }
        bar.show(typist.choices, new: new)
    }

    // MARK: Coming and going

    func appeared() {
        isShown = true; clips.wake()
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

    private func tick() {
        lookAtClipboard(); ticks += 1
        if ticks % 4 == 0 { diary.still(Board.memory()) }
    }

    func left() {
        isShown = false; diary.closed()
        watch?.invalidate(); watch = nil; closeEmoji(); endSearch()
        pad.letGo(); save(); note("closed")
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
        v.search = { [weak self] in self?.closeEmoji(); self?.search("") }
        v.frame = bounds; addSubview(v); emoji = v; uncover()
    }
    private func closeEmoji() { emoji?.removeFromSuperview(); emoji = nil; uncover() }

    /// The keys type into the search until something is chosen.
    private func search(_ text: String) {
        asked = text; pad.swipes = false; pad.symbols = false; pad.shift = .off
        uncover()
        find.show(text, text.isEmpty ? recent : book?.find(text) ?? [], look)
    }
    private func endSearch() {
        guard asked != nil else { return }
        asked = nil; uncover()
        typist.arrived()
    }

    func add(names: Set<String>, shortcuts: [String: String]) { owner.names = names; owner.shortcuts = shortcuts }

    /// Numbers only. What is typed or copied never gets into a log.
    private func note(_ what: String) {
        let t = typist.tally, mb = Board.memory()
        Self.log.notice("\(what, privacy: .public): \(mb, privacy: .public) MB, \(t.words, privacy: .public) words, \(t.fixed, privacy: .public) corrected, \(t.takenBack, privacy: .public) taken back, \(self.clips.all.count, privacy: .public) copies, full access \(self.hasAccess, privacy: .public)")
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

    private func openPanel() {
        let t = typist.tally
        panel.open(options: typist.options, access: hasAccess, learned: owner.wordCount,
                   facts: "\(t.words) words typed, \(t.fixed) corrected, \(t.takenBack) taken back. \(owner.wordCount) learned. \(Board.memory()) MB in use\(diary.ends.times == 0 ? "" : ", ended while open \(diary.ends.times)x, last at \(diary.ends.mb) MB"). Nothing you type or copy leaves this iPhone.")
        panel.isHidden = false; bringSubviewToFront(panel); uncover()
    }

    func closePanel() { panel.isHidden = true; uncover(); typist.arrived() }

    // MARK: Keys

    private func click() {
        if typist.options.sound { UIDevice.current.playInputClick() }
        if typist.options.tap, hasAccess { tap.impactOccurred(intensity: 0.6); tap.prepare() }
    }

    func keysDown(_ key: Key) { click() }

    func keys(_ view: KeysView, pressed key: Key, touch: Touch?) {
        if let a = asked {
            switch key {
            case .text(let s): search(a + s)
            case .space: search(a + " ")
            case .symbols: pad.symbols = true
            case .letters: pad.symbols = false
            case .enter: if let e = book?.find(a).first { endSearch(); typist.put(e) } else { endSearch() }
            case .emoji: endSearch(); openEmoji()
            case .shift, .delete, .globe: break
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
        if let a = asked { search(words ? "" : String(a.dropLast())); return }
        if words { typist.deleteWord() } else { typist.delete() }
    }
    func keysMove(by n: Int) { if asked == nil { typist.move(by: n) } }
    func keysBringBack() { if asked == nil { typist.bringBack() } }
    func keysSwiped(_ path: [Touch]) -> Bool { asked == nil && typist.swipe(path) }
}
