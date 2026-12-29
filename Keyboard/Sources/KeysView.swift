import UIKit

protocol KeysViewDelegate: AnyObject {
    func keys(_ view: KeysView, pressed key: Key, touch: Touch?)
    func keysDown(_ key: Key)
    /// Where the fingers land and which letters are likely, for a touch between two keys. Nil: only the place counts.
    func keysAim() -> (lean: [UInt8: Touch], odds: [UInt8: Float])?
    /// Such a touch went to another key than the one right under it.
    func keysAimed()
    func keysDelete(words: Bool)
    func keysMove(by characters: Int)
    func keysBringBack()
    /// A line was drawn over the keys. False if it was no word.
    func keysSwiped(_ path: [Touch]) -> Bool
}

/// The keys. One view takes every touch, so that two thumbs can overlap and no place between two keys is dead.
final class KeysView: UIView {
    weak var delegate: KeysViewDelegate?
    /// The view the enlarged key is shown in: it may reach over the bar.
    weak var stage: UIView?
    var palette = Palette.night { didSet { paint() } }
    var symbols = false { didSet { if symbols != oldValue { build() } } }
    var swipes = true
    var globe = false { didSet { if globe != oldValue { build() } } }
    var shift = Typist.Shift.off { didSet { if shift != oldValue { letters() } } }
    var enter = "return" { didSet { if enter != oldValue { letters(); paint() } } }
    var enterStrong = false { didSet { if enterStrong != oldValue { paint() } } }

    private var keys = Keys(symbols: false, width: 390, height: 240, globe: false)
    private var caps = [Cap]()
    private var pressed = [UITouch: Press]()
    private let pop = Pop()
    private var timer: Timer?
    private var deletes = 0
    private var gliding: (touch: UITouch, x: CGFloat)?
    private let trail = CAShapeLayer()

    private final class Press {
        let cell: Int, spot: CGPoint, start: CGPoint
        var more = [String](), pick = 0, done = false
        var path = [CGPoint](), long: CGFloat = 0, swiping = false   // a line over the letters
        var erasing = false, words = 0                               // sliding on delete
        init(cell: Int, spot: CGPoint) { self.cell = cell; self.spot = spot; start = spot; path = [spot] }
    }

    /// One key as it is drawn.
    private final class Cap: UIView {
        let label = UILabel(), icon = UIImageView()
        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            layer.cornerRadius = 7; layer.cornerCurve = .continuous
            label.textAlignment = .center; label.adjustsFontSizeToFitWidth = true; label.minimumScaleFactor = 0.6; label.baselineAdjustment = .alignCenters
            icon.contentMode = .center
            addSubview(label); addSubview(icon)
        }
        required init?(coder: NSCoder) { nil }
        override func layoutSubviews() { label.frame = bounds.insetBy(dx: 2, dy: 0); icon.frame = bounds }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        trail.fillColor = nil; trail.lineWidth = 6; trail.lineCap = .round; trail.lineJoin = .round; trail.zPosition = 5
        layer.addSublayer(trail)
        build()
    }
    required init?(coder: NSCoder) { nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        if abs(keys.width - bounds.width) > 0.5 || abs(keys.height - bounds.height) > 0.5 { build() }
    }

    /// The keys are there, and inside of it.
    var isDrawn: Bool { bounds.height > 80 && caps.count > 20 && (caps.last?.frame.maxY ?? 0) <= bounds.height + 1 }

    // MARK: Drawing

    private func build() {
        guard bounds.width > 100, bounds.height > 80 else { return }
        letGo()
        keys = Keys(symbols: symbols, width: bounds.width, height: bounds.height, globe: globe)
        while caps.count < keys.cells.count { let c = Cap(); addSubview(c); caps.append(c) }
        while caps.count > keys.cells.count { caps.removeLast().removeFromSuperview() }
        for (c, cap) in zip(keys.cells, caps) {
            cap.frame = CGRect(x: c.x, y: c.y, width: c.w, height: c.h).insetBy(dx: 2.75, dy: c.row == 0 ? 3 : 4)
        }
        letters(); paint(); describe()
    }

    private func title(_ cell: Keys.Cell) -> String {
        switch cell.key {
        case .text(let s): return shift != .off && cell.row > 0 ? s.uppercased() : s
        case .symbols: return "#+="
        case .letters: return "ABC"
        case .enter: return enter
        case .space: return ""
        default: return ""
        }
    }

    private func letters() {
        for (c, cap) in zip(keys.cells, caps) {
            let t = title(c)
            if cap.label.text != t { cap.label.text = t }
            var icon: UIImage?
            switch c.key {
            case .text: cap.label.font = .systemFont(ofSize: c.row == 0 ? 18 : 23, weight: .regular)
            case .shift: icon = symbol(shift == .locked ? "capslock.fill" : shift == .on ? "shift.fill" : "shift", 18)
            case .delete: icon = symbol("delete.left", 18)
            case .globe: icon = symbol("globe", 18)
            case .emoji: icon = symbol("face.smiling", 18)
            case .enter:
                cap.label.font = .systemFont(ofSize: 16, weight: .medium)
                if enter == "return" { icon = symbol("return", 17, .medium); cap.label.text = "" }
            default: cap.label.font = .systemFont(ofSize: 15, weight: .medium)
            }
            cap.icon.image = icon
        }
        if let i = keys.cells.firstIndex(where: { $0.key == .shift }) { paint(i) }
    }

    private func paint() { for i in caps.indices { paint(i) } }

    private func paint(_ i: Int) {
        guard i < caps.count, i < keys.cells.count else { return }
        let c = keys.cells[i], cap = caps[i]
        let down = pressed.values.contains { $0.cell == i && !$0.done }
        var back = palette.key, ink = palette.ink
        switch c.key {
        case .text: if c.row == 0 { back = palette.side; ink = palette.ink }
        case .space: break
        case .shift: back = shift == .off ? palette.side : palette.ink; ink = shift == .off ? palette.ink : palette.back
        case .enter where enterStrong: back = palette.accent; ink = palette.onAccent
        default: back = palette.side
        }
        if down { back = palette.down; if c.key == .shift { ink = palette.ink } }
        cap.backgroundColor = back; cap.label.textColor = ink; cap.icon.tintColor = ink
        cap.alpha = gliding == nil ? 1 : 0.45
    }

    // MARK: Touches

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches.sorted(by: { $0.timestamp < $1.timestamp }) {
            if gliding != nil { continue }
            // the next thumb is down: the key before it counts now
            for (old, p) in pressed where !p.done { commit(old, p) }
            let at = t.location(in: self), under = keys.at(at.x, at.y)
            var i = under
            if !symbols, let aim = delegate?.keysAim() { i = keys.at(at.x, at.y, leaning: aim.lean, odds: aim.odds) }
            if i != under { delegate?.keysAimed() }
            let key = keys.cells[i].key
            let press = Press(cell: i, spot: at)
            pressed[t] = press
            delegate?.keysDown(key)
            stop()
            switch key {
            case .shift:
                press.done = true; delegate?.keys(self, pressed: key, touch: nil)
            case .delete:
                press.done = true; press.erasing = true; delegate?.keysDelete(words: false); deletes = 0
                timer = every(0.42) { [weak self] in self?.again() }
            case .space:
                timer = every(0.32) { [weak self] in self?.glide(t) }
            case .text(let s):
                show(i, s)
                timer = every(0.38) { [weak self] in self?.offer(t) }
            default: break
            }
            paint(i)
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            let at = t.location(in: self)
            if let g = gliding, g.touch == t {
                let n = Int((at.x - g.x) / 9)
                if n != 0 { delegate?.keysMove(by: n); gliding = (t, g.x + CGFloat(n) * 9) }
                continue
            }
            guard let p = pressed[t] else { continue }
            if p.erasing {
                // left takes a word at a time, back to the right returns them
                let n = max(-4, Int((p.start.x - at.x) / (keys.unit * 0.8)))
                if n != p.words { stop() }
                while p.words < n { p.words += 1; delegate?.keysDown(.delete); delegate?.keysDelete(words: true) }
                while p.words > n { p.words -= 1; delegate?.keysDown(.delete); delegate?.keysBringBack() }
                continue
            }
            if p.done { continue }
            if canSwipe(p) {
                for c in event?.coalescedTouches(for: t) ?? [t] {
                    let q = c.location(in: self), l = p.path[p.path.count - 1], d = hypot(q.x - l.x, q.y - l.y)
                    if d > 2 { p.path.append(q); p.long += d }
                }
                if !p.swiping, hypot(at.x - p.start.x, at.y - p.start.y) > keys.unit * 0.8 {
                    p.swiping = true; stop(); pop.removeFromSuperview(); paint(p.cell)
                }
                if p.swiping { draw(p.path) }
                continue
            }
            if !p.more.isEmpty { choose(p, at) } else if keys.cells[p.cell].key != .space {
                // the finger went on to another key
                let i = keys.at(at.x, at.y)
                if i != p.cell, hypot(at.x - p.start.x, at.y - p.start.y) > keys.unit * 0.55 {
                    let q = Press(cell: i, spot: at)
                    pressed[t] = q; stop(); paint(p.cell); paint(i)
                    if case .text(let s) = keys.cells[i].key { show(i, s); timer = every(0.38) { [weak self] in self?.offer(t) } } else { pop.removeFromSuperview() }
                    // delete and shift work when they are touched, not when a finger slides over them
                    if [.delete, .shift].contains(keys.cells[i].key) { q.done = true }
                }
            }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            if gliding?.touch == t { gliding = nil; pressed[t] = nil; stop(); paint(); continue }
            guard let p = pressed[t] else { continue }
            if !p.done { commit(t, p) }
            pressed[t] = nil; paint(p.cell)
            if pressed.isEmpty { stop() }
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches { if let p = pressed.removeValue(forKey: t) { paint(p.cell) }; if gliding?.touch == t { gliding = nil; paint() } }
        stop(); pop.removeFromSuperview(); fade()
    }

    /// Letters and the numbers above them, as long as nothing is offered over the key.
    private func canSwipe(_ p: Press) -> Bool {
        guard swipes, !symbols, p.more.isEmpty, case .text = keys.cells[p.cell].key else { return false }
        return keys.cells[p.cell].row < 4
    }

    private func draw(_ path: [CGPoint]) {
        let line = UIBezierPath(), last = path.suffix(60)
        for (i, p) in last.enumerated() { if i == 0 { line.move(to: p) } else { line.addLine(to: p) } }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        trail.removeAllAnimations(); trail.opacity = 1; trail.strokeColor = palette.trail.cgColor; trail.path = line.cgPath
        CATransaction.commit()
    }

    private func fade() {
        guard trail.path != nil else { return }
        let a = CABasicAnimation(keyPath: "opacity"); a.fromValue = trail.opacity; a.toValue = 0; a.duration = 0.18
        trail.opacity = 0; trail.add(a, forKey: "fade")
    }

    private func commit(_ t: UITouch, _ p: Press) {
        p.done = true
        if p.swiping {
            fade(); paint(p.cell)
            let q = t.location(in: self)
            if let l = p.path.last, l != q { p.path.append(q) }
            // too short for a line, or no word: then it was a press on the first key
            if p.long > keys.unit * 0.9, delegate?.keysSwiped(p.path.map { keys.touch($0.x, $0.y) }) == true { return }
            if p.long > keys.unit * 2 { return }
        }
        guard p.cell < keys.cells.count else { return }
        let c = keys.cells[p.cell]
        pop.removeFromSuperview(); paint(p.cell)
        if !p.more.isEmpty { delegate?.keys(self, pressed: .text(p.more[p.pick]), touch: nil); return }
        delegate?.keys(self, pressed: c.key, touch: keys.touch(p.spot.x, p.spot.y))
    }

    func letGo() { stop(); pressed = [:]; gliding = nil; pop.removeFromSuperview(); trail.path = nil }

    private func every(_ seconds: Double, _ block: @escaping () -> Void) -> Timer {
        let t = Timer(timeInterval: seconds, repeats: false) { _ in block() }
        RunLoop.main.add(t, forMode: .common)
        return t
    }
    private func stop() { timer?.invalidate(); timer = nil }

    private func again() {
        deletes += 1
        delegate?.keysDelete(words: deletes > 14)
        timer = every(deletes > 14 ? 0.2 : 0.085) { [weak self] in self?.again() }
    }

    /// Space held down: the finger moves the cursor.
    private func glide(_ t: UITouch) {
        guard let p = pressed[t], !p.done else { return }
        p.done = true; gliding = (t, t.location(in: self).x); paint()
        delegate?.keysDown(.space)
    }

    // MARK: The enlarged key

    private func show(_ i: Int, _ s: String) {
        guard let stage else { return }
        pop.show([title(keys.cells[i])], 0, over: caps[i].convert(caps[i].bounds, to: stage), in: stage, palette)
    }

    private func offer(_ t: UITouch) {
        guard let stage, let p = pressed[t], !p.done, case .text(let s) = keys.cells[p.cell].key else { return }
        let more = Keys.more(s, upper: shift != .off)
        guard !more.isEmpty else { return }
        p.more = more
        pop.show(more, 0, over: caps[p.cell].convert(caps[p.cell].bounds, to: stage), in: stage, palette)
        choose(p, t.location(in: self))
        delegate?.keysDown(.space)
    }

    private func choose(_ p: Press, _ at: CGPoint) {
        guard let stage else { return }
        // where the finger is under it decides; it starts on the first one, above the key
        let x = convert(at, to: stage).x
        let i = abs(at.x - p.start.x) < 6 && p.pick == 0 ? 0 : pop.index(x)
        if i != p.pick { p.pick = i; delegate?.keysDown(.space) }
        pop.mark(p.pick)
    }

    // MARK: For VoiceOver, and for the tests

    private final class Spoken: UIAccessibilityElement {
        var act: () -> Void = {}
        override func accessibilityActivate() -> Bool { act(); return true }
    }

    private func describe() {
        accessibilityElements = zip(keys.cells, caps).map { c, cap in
            let e = Spoken(accessibilityContainer: self)
            e.accessibilityTraits = .keyboardKey
            e.accessibilityFrameInContainerSpace = cap.frame
            switch c.key {
            case .text(let s): e.accessibilityLabel = s; e.accessibilityIdentifier = "key-" + s
            case .shift: e.accessibilityLabel = "Shift"; e.accessibilityIdentifier = "key-shift"
            case .delete: e.accessibilityLabel = "Delete"; e.accessibilityIdentifier = "key-delete"
            case .symbols: e.accessibilityLabel = "Symbols"; e.accessibilityIdentifier = "key-symbols"
            case .letters: e.accessibilityLabel = "Letters"; e.accessibilityIdentifier = "key-letters"
            case .space: e.accessibilityLabel = "Space"; e.accessibilityIdentifier = "key-space"
            case .enter: e.accessibilityLabel = enter; e.accessibilityIdentifier = "key-enter"
            case .emoji: e.accessibilityLabel = "Emoji"; e.accessibilityIdentifier = "key-emoji"
            case .globe: e.accessibilityLabel = "Next keyboard"; e.accessibilityIdentifier = "key-globe"
            }
            e.act = { [weak self] in
                guard let self else { return }
                if c.key == .delete { self.delegate?.keysDelete(words: false) } else { self.delegate?.keys(self, pressed: c.key, touch: nil) }
            }
            return e
        }
    }

    /// The place of the globe, for the button iOS wants there.
    var globeFrame: CGRect? { keys.cells.firstIndex { $0.key == .globe }.map { caps[$0].frame } }
}

/// The key above the finger, and what it offers when it is held.
private final class Pop: UIView {
    private var labels = [UILabel]()
    private var palette = Palette.night
    private let mark = UIView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        layer.cornerRadius = 10; layer.cornerCurve = .continuous
        layer.shadowColor = UIColor.black.cgColor; layer.shadowOpacity = 0.35; layer.shadowRadius = 8; layer.shadowOffset = CGSize(width: 0, height: 3)
        mark.layer.cornerRadius = 7; mark.layer.cornerCurve = .continuous
        addSubview(mark)
    }
    required init?(coder: NSCoder) { nil }

    func show(_ texts: [String], _ pick: Int, over key: CGRect, in stage: UIView, _ p: Palette) {
        palette = p; backgroundColor = p.pop
        while labels.count < texts.count { let l = UILabel(); l.textAlignment = .center; addSubview(l); labels.append(l) }
        let one = texts.count == 1, w = one ? key.width + 14 : max(key.width, 36), h: CGFloat = 46
        let width = one ? w : w * CGFloat(texts.count) + 8
        // the first choice is right above the finger, unless there is no room to the right
        var x = one ? key.midX - w / 2 : key.midX - w / 2 - 4
        x = min(max(2, x), stage.bounds.width - width - 2)
        // nothing can be drawn above the keyboard's own edge
        frame = CGRect(x: x, y: max(1, key.minY - h - 4), width: width, height: h)
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: 10).cgPath
        for (i, l) in labels.enumerated() {
            l.isHidden = i >= texts.count
            guard i < texts.count else { continue }
            l.text = texts[i]; l.textColor = p.ink
            l.font = .systemFont(ofSize: one ? 29 : 23)
            l.frame = CGRect(x: one ? 0 : 4 + w * CGFloat(i), y: 0, width: w, height: h)
        }
        mark.isHidden = one; mark.backgroundColor = p.accent
        if superview !== stage { stage.addSubview(self) } else { stage.bringSubviewToFront(self) }
        self.mark(pick)
    }

    func mark(_ i: Int) {
        guard i < labels.count, !mark.isHidden else { return }
        mark.frame = labels[i].frame.insetBy(dx: 0, dy: 4)
        for (k, l) in labels.enumerated() { l.textColor = k == i ? palette.onAccent : palette.ink }
    }

    func index(_ x: CGFloat) -> Int {
        let n = labels.filter { !$0.isHidden }.count
        return min(max(0, Int((x - frame.minX - 4) / max(1, labels[0].frame.width))), n - 1)
    }
}
