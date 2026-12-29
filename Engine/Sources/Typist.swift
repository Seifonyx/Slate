import Foundation

/// The text field, as much of it as iOS lets a keyboard see.
public protocol Page: AnyObject {
    var before: String { get }
    var after: String { get }
    func insert(_ text: String)
    func deleteBackward()
    func move(by characters: Int)
}

/// What the text field asked for.
public struct Field: Equatable {
    public enum Capitals { case none, words, sentences, all }
    public var corrects = true, capitals = Capitals.sentences
    /// An address, a user name, a code: nothing in it is corrected, suggested or learned.
    public var exact = false
    public init(corrects: Bool = true, capitals: Capitals = .sentences, exact: Bool = false) { self.corrects = corrects; self.capitals = capitals; self.exact = exact }
}

public struct Options: Codable, Equatable {
    public var correct = true, fullStop = true, sound = true, tap = true, swipe = true, emoji = true, franko = true
    /// A touch between two keys goes to the likelier letter, and the keys follow where this person's fingers land.
    public var aim = true
    /// 0 to 2: how high the keys are, and how strong the vibration.
    public var height = 1, strength = 1
    public init() {}
    /// Settings saved by an older version don't have every switch.
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        func on(_ k: CodingKeys) -> Bool { ((try? c.decodeIfPresent(Bool.self, forKey: k)) ?? nil) ?? true }
        correct = on(.correct); fullStop = on(.fullStop); sound = on(.sound); tap = on(.tap); swipe = on(.swipe); emoji = on(.emoji); franko = on(.franko); aim = on(.aim)
        height = max(0, min(2, ((try? c.decodeIfPresent(Int.self, forKey: .height)) ?? nil) ?? 1))
        strength = max(0, min(2, ((try? c.decodeIfPresent(Int.self, forKey: .strength)) ?? nil) ?? 1))
    }
}

/// Turns keys into text: finishes words, corrects them, takes a correction back.
public final class Typist {
    public enum Shift: Equatable { case off, on, locked }
    public struct Choice: Equatable {
        public enum Kind { case typed, fix, other, next, back, swap, emoji, restore, sum }
        public var text: String, kind: Kind
    }
    /// Only numbers, never words: the proof that it works.
    public struct Tally: Codable, Equatable {
        public var words = 0, fixed = 0, takenBack = 0, aimed = 0
        public init() {}
        public init(from d: Decoder) throws {
            let c = try d.container(keyedBy: CodingKeys.self)
            func n(_ k: CodingKeys) -> Int { ((try? c.decodeIfPresent(Int.self, forKey: k)) ?? nil) ?? 0 }
            words = n(.words); fixed = n(.fixed); takenBack = n(.takenBack); aimed = n(.aimed)
        }
    }

    public let brain: Brain
    public weak var page: Page?
    public var field = Field() { didSet { if field != oldValue { arrived() } } }
    public var options = Options() { didSet { brain.offersFranko = options.franko } }
    public private(set) var shift = Shift.off
    public private(set) var choices = [Choice]()
    public var tally = Tally()
    public var changed: () -> Void = {}
    public var emoji: Emoji?
    /// An emoji was used: it goes to the front of the recent ones.
    public var used: (String) -> Void = { _ in }

    private var touches = [Touch?]()
    private var look = Look()
    private var last: (typed: String, now: String, end: String, slips: [String])?   // the correction just made, and the words in it that were changed
    private var prior: (word: String, touches: [Touch?], before: [String], fresh: Bool, named: Bool)?   // the word before, left as it was
    private var recent = [(typed: String, now: String)]()          // the last corrections, to see when one is deleted
    private var restored: String?                                  // a word whose correction was taken back
    private var spaced = false                                     // the space came with a chosen word
    private var spaceAt = Date.distantPast
    private var shiftAt = Date.distantPast
    private var autoShift = false
    private var named = false                                      // the word's capital was asked for
    private var busy = false
    private var swiped: (word: String, others: [String])?          // the word a swipe just wrote
    private var gone = ""                                          // what the last deletes took away
    private var goneFrom = ""                                      // the text they left: elsewhere nothing is offered back

    public init(brain: Brain) { self.brain = brain }

    // MARK: Reading the page

    static func isWord(_ c: Character) -> Bool { c.isLetter || c.isNumber || c == "'" || c == "\u{2019}" }

    struct Place { var word = "", words = [String](), fresh = true, exact = false }

    /// The word the cursor is at the end of, and what came before it.
    func place() -> Place {
        let text = page?.before ?? ""
        var p = Place()
        var i = text.endIndex
        while i > text.startIndex, Self.isWord(text[text.index(before: i)]) { i = text.index(before: i) }
        p.word = String(text[i...])
        let rest = text[..<i]
        if let c = rest.last, !c.isWhitespace, !"([{\"\u{201C}\u{2018}*_~.,!?:;\u{2026}".contains(c) && !c.unicodeScalars.contains(where: { $0.properties.isEmoji && $0.value > 0x238 }) { p.exact = true }
        // www.site, name.surname
        if let c = rest.last, c == ".", !p.word.isEmpty { p.exact = true }
        let end = rest.trimmingCharacters(in: .whitespaces)
        p.fresh = end.isEmpty || ".!?\u{2026}\n\u{061F}".contains(end.last!)
        p.words = rest.suffix(160).split { !Self.isWord($0) }.suffix(8).map(String.init)
        // the first of them may be cut in half
        if rest.count > 160, p.words.count > 1 { p.words.removeFirst() }
        return p
    }

    /// iOS shows only the last part of a long text.
    private func endsWith(_ s: String) -> Bool {
        let b = page?.before ?? ""
        return b.hasSuffix(s) || b.count >= 20 && s.count > b.count && s.hasSuffix(b)
    }

    private var inWord: Bool { page?.after.first.map(Self.isWord) ?? false }

    /// How likely each letter is now, for a touch between two keys. Nil where only the place counts.
    public var odds: [UInt8: Float]? {
        guard !field.exact, !inWord else { return nil }
        let p = place()
        return p.exact ? nil : brain.odds(after: p.word, before: p.words)
    }

    /// The keyboard opens, maybe in another app: nothing from before belongs here.
    public func opened() {
        last = nil; prior = nil; recent = []; restored = nil; swiped = nil; gone = ""; touches = []; spaced = false; spaceAt = .distantPast
        if shift != .locked { shift = .off; autoShift = false }
        arrived()
    }

    /// The cursor is somewhere new, or the field is.
    public func arrived() {
        if busy { return }
        if let l = last, !endsWith(l.now + l.end) { last = nil }
        if !(page?.before.hasSuffix(" ") ?? false) { spaced = false }
        if let s = swiped, !(page?.before.hasSuffix(s.word) ?? false) { swiped = nil }
        if !gone.isEmpty {
            // iOS shows more or less of the text from one moment to the next, so only its end counts
            let a = (page?.before ?? "").suffix(20), b = goneFrom.suffix(20)
            if a.isEmpty != b.isEmpty || !(a.hasSuffix(b) || b.hasSuffix(a)) { gone = "" }
        }
        setCapitals(); refresh()
    }

    private func setCapitals() {
        if shift == .locked { return }
        // a shift the person pressed waits for its letter
        if shift == .on && !autoShift { return }
        let text = page?.before ?? ""
        let want: Bool
        switch field.capitals {
        case .none: want = false
        case .all: want = true
        case .words: want = text.last.map { $0.isWhitespace } ?? true
        case .sentences:
            let end = text.trimmingCharacters(in: .whitespaces)
            want = end.isEmpty || end.last == "\n" || (text.last?.isWhitespace == true && ".!?\u{2026}\u{061F}".contains(end.last!))
        }
        shift = want ? .on : .off; autoShift = want
    }

    private func refresh() {
        let p = place()
        if touches.count != p.word.utf8.count { touches = Array((touches + [Touch?](repeating: nil, count: 64)).prefix(p.word.utf8.count)) }
        look = Look(typed: p.word); choices = []
        if let s = swiped, s.word == p.word {
            choices = s.others.prefix(3).map { Choice(text: $0, kind: .swap) }
        } else if !field.exact, !p.exact, !inWord {
            look = brain.look(p.word, before: p.words, fresh: p.fresh, touches: touches, named: named)
            if !look.isPhrase && (!options.correct || !field.corrects) || restored == p.word { if let f = look.fix { look.others.insert(f, at: 0); look.fix = nil } }
            if let l = last { choices = [Choice(text: l.typed, kind: .back)] }
            if let f = look.fix {
                choices = [Choice(text: p.word, kind: .typed), Choice(text: f, kind: .fix)] + look.others.prefix(1).map { Choice(text: $0, kind: .other) }
            } else {
                choices += look.others.prefix(3 - choices.count).map { Choice(text: $0, kind: p.word.isEmpty ? .next : .other) }
            }
        }
        if options.emoji, !field.exact, !p.exact, !inWord {
            let word = p.word.isEmpty ? (p.fresh || !(page?.before.last?.isWhitespace ?? false) ? nil : p.words.last) : look.fix ?? p.word
            if let word, let e = emoji?.goes(with: word) { choices = choices.prefix(2) + [Choice(text: e, kind: .emoji)] }
        }
        if !field.exact, !inWord, let s = Sum.last(in: page?.before ?? "") { choices = [Choice(text: s.result, kind: .sum)] + choices.prefix(2) }
        // a word or more is gone: it can come back
        if p.word.isEmpty || swiped == nil, gone.filter({ !$0.isWhitespace }).count >= 4 {
            choices = [Choice(text: gone.trimmingCharacters(in: .whitespacesAndNewlines), kind: .restore)] + choices.prefix(2)
        }
        changed()
    }

    // MARK: Keys

    public func type(_ text: String, touch: Touch? = nil) {
        guard let page else { return }
        busy = true; gone = ""
        if text.count == 1, Self.isWord(text.first!) {
            // a letter after a swiped word starts the next one
            if text != "'", let s = swiped, s.word == place().word { finish(end: " "); page.insert(" "); setCapitals() }
            swiped = nil
            let cased = shift == .off ? text : text.uppercased()
            if !(page.before.last.map(Self.isWord) ?? false) { named = shift == .on && !autoShift }
            page.insert(cased)
            touches += cased.utf8.count == 1 ? [touch] : [Touch?](repeating: nil, count: cased.utf8.count)
            last = nil; spaced = false
            if shift == .on { shift = .off; autoShift = false }
        } else {
            // "word ." after a chosen word: the space it came with goes
            if spaced, text.count == 1, ".,!?:;)\u{2026}".contains(text.first!), page.before.hasSuffix(" ") { page.deleteBackward() }
            finish(end: text); page.insert(text); spaced = false
            if shift == .on { shift = .off; autoShift = false }
        }
        spaceAt = .distantPast
        busy = false
        setCapitals(); refresh()
    }

    public func space(now: Date = Date()) {
        guard let page else { return }
        busy = true; gone = ""
        let text = page.before
        if options.fullStop, !field.exact, now.timeIntervalSince(spaceAt) < 0.6, text.hasSuffix(" "),
           let c = text.dropLast().last, c.isLetter || c.isNumber || "'\")".contains(c) {
            page.deleteBackward(); page.insert(". "); last = nil; spaceAt = .distantPast
        } else if spaced, text.hasSuffix(" ") {
            // the chosen word brought its space already
        } else {
            finish(end: " "); page.insert(" "); spaceAt = now
        }
        spaced = false; busy = false
        setCapitals(); refresh()
    }

    /// Everything that ends a word comes through here.
    private func finish(end: String) {
        guard let page else { return }
        last = nil
        let p = place(), was = prior
        prior = nil
        defer { touches = []; restored = nil; swiped = nil }
        guard !p.word.isEmpty, !field.exact, !p.exact, !inWord else { return }
        tally.words += 1
        if swiped?.word == p.word { brain.finished(p.word, before: p.words, fresh: p.fresh); return }
        if restored == p.word { brain.undone(p.word) }
        else if brain.owner.doubts.contains(p.word.lowercased()) { brain.refuse(p.word) }  // corrected, deleted, typed again
        else if !"@_/\\=".contains(end) {  // teh@..., teh_... are names of something
            let l = look.typed == p.word ? look : brain.look(p.word, before: p.words, fresh: p.fresh, touches: touches, named: named)
            if l.isPhrase, let f = l.fix, f != p.word {
                for _ in p.word { page.deleteBackward() }
                page.insert(f); last = (p.word, f, end, [])
                return
            }
            if options.correct, field.corrects {
                let f = l.fix ?? p.word, isFixed = f != p.word
                // what came before may only make sense now
                var old = ""
                if let q = was, p.words.last == q.word, page.before.hasSuffix(q.word + " " + p.word),
                   let g = brain.again(q.word, before: q.before, fresh: q.fresh, touches: q.touches, named: q.named, next: f), g != q.word {
                    old = q.word + " "; brain.owner.untyped(q.word)
                    for _ in old + p.word { page.deleteBackward() }
                    page.insert(g + " " + f); put(q.word, g)
                    last = (old + p.word, g + " " + f, end, [q.word] + (isFixed ? [p.word] : []))
                } else if isFixed {
                    for _ in p.word { page.deleteBackward() }
                    page.insert(f); last = (p.word, f, end, [p.word])
                }
                if isFixed {
                    put(p.word, f)
                    if f.utf8.count == touches.count { brain.learnFingers(f, touches) }
                    return
                }
            }
        }
        if restored == nil { brain.learnFingers(p.word, touches) }
        if end == " ", restored == nil { prior = (p.word, touches, p.words, p.fresh, named) }
        brain.finished(p.word, before: p.words, fresh: p.fresh)
    }

    private func put(_ typed: String, _ now: String) {
        if now.lowercased() != typed.lowercased() { tally.fixed += 1 }
        recent = recent.suffix(11) + [(typed, now)]
    }

    /// One press of delete. Right after a correction it brings back what was typed.
    public func delete() {
        guard let page else { return }
        busy = true; prior = nil
        if last != nil { takeBack(end: "") }
        else if let s = swiped, s.word == place().word {
            // a swipe is taken back whole
            for _ in s.word { page.deleteBackward() }
            swiped = nil; gone = ""
        } else {
            if let c = page.before.last { gone = String(c) + gone }
            page.deleteBackward()
            if !touches.isEmpty { touches.removeLast() }
            if let r = restored, !place().word.hasPrefix(r) { restored = nil }
            noticeGone()
        }
        goneFrom = page.before
        spaced = false; busy = false; spaceAt = .distantPast
        setCapitals(); refresh()
    }

    /// Delete held down for a while.
    public func deleteWord() {
        guard let page else { return }
        busy = true; last = nil; prior = nil; swiped = nil
        let text = page.before
        var n = 0, seen = false
        for c in text.reversed() {
            if c.isWhitespace { if seen { break } } else { seen = true }
            n += 1
        }
        gone = String(text.suffix(n)) + gone
        for _ in 0..<max(1, n) { page.deleteBackward() }
        goneFrom = page.before
        noticeGone()
        touches = []; restored = nil; busy = false
        setCapitals(); refresh()
    }

    /// A corrected word was deleted. If the same is typed again, that is what was meant, and it stays so for good. Only deleting it
    /// isn't enough: somebody may just have thought of something else to say.
    private func noticeGone() {
        guard !recent.isEmpty, !(page?.before.last.map(Self.isWord) ?? false) else { return }
        let words = " " + gone.split { !Self.isWord($0) }.joined(separator: " ") + " "
        for r in recent where words.contains(" " + r.now + " ") { brain.owner.doubts.insert(r.typed.lowercased()) }
        recent.removeAll { words.contains(" " + $0.now + " ") }
    }

    /// The finger slides back over delete: the last word that went returns.
    public func bringBack() {
        guard let page, !gone.isEmpty else { return }
        busy = true; brain.owner.doubts = []
        let word = gone.prefix { $0.isWhitespace } + gone.drop { $0.isWhitespace }.prefix { !$0.isWhitespace }
        let rest = gone.dropFirst(word.count), space = rest.prefix { $0.isWhitespace }
        page.insert(String(word + space)); gone = String(rest.dropFirst(space.count)); goneFrom = page.before
        touches = []; busy = false
        setCapitals(); refresh()
    }

    // MARK: Swiping

    /// A line over the keys becomes a word. False if it isn't one.
    @discardableResult public func swipe(_ path: [Touch]) -> Bool {
        guard let page, options.swipe, !field.exact, !inWord else { return false }
        busy = true
        defer { busy = false; setCapitals(); refresh() }
        var p = place()
        let words = p.word.isEmpty ? p.words : p.words + [p.word]
        let found = brain.swiped(path, before: words, fresh: p.word.isEmpty && p.fresh)
        guard !found.isEmpty else { return false }
        gone = ""
        if !p.word.isEmpty { finish(end: " "); page.insert(" "); if shift == .on { shift = .off } }
        else if let c = page.before.last, ".,!?:;)\u{2026}".contains(c) { page.insert(" "); setCapitals() }
        p = place()
        let cased = found.map { shift == .locked ? $0.uppercased() : shift == .on ? Brain.capital($0) : $0 }
        page.insert(cased[0])
        swiped = (cased[0], Array(cased.dropFirst())); last = nil; spaced = false; touches = []; spaceAt = .distantPast
        if shift == .on { shift = .off; autoShift = false }
        return true
    }

    /// From the list of emoji.
    public func put(_ e: String) {
        busy = true; finish(end: " "); page?.insert(e); gone = ""; last = nil; spaced = false; busy = false
        used(e); setCapitals(); refresh()
    }

    private func takeBack(end: String) {
        guard let page, let l = last else { return }
        last = nil
        guard endsWith(l.now + l.end) else { page.deleteBackward(); return }
        for _ in l.now + l.end { page.deleteBackward() }
        page.insert(l.typed + end)
        touches = []; tally.takenBack += 1
        // a phrase stays one, and a sum is no word: neither has any
        recent.removeAll { l.slips.contains($0.typed) }
        for w in l.slips { brain.refuse(w); if !end.isEmpty { brain.undone(w) } }
        if end.isEmpty { restored = l.typed.allSatisfy(Self.isWord) ? l.typed : nil }
    }

    public func choose(_ choice: Choice) {
        guard let page else { return }
        busy = true
        let p = place()
        if choice.kind != .restore { gone = "" }
        switch choice.kind {
        case .restore:
            // it went from before the cursor, so it goes back there
            page.insert(gone); gone = ""; brain.owner.doubts = []
        case .sum:
            guard let s = Sum.last(in: page.before) else { break }
            if !s.isAsked { for _ in s.typed { page.deleteBackward() } }
            page.insert(s.result); spaced = false; last = s.isAsked ? nil : (s.typed, s.result, "", [])
        case .swap:
            guard let s = swiped else { break }
            for _ in s.word { page.deleteBackward() }
            page.insert(choice.text)
            swiped = (choice.text, [s.word] + s.others.filter { $0 != choice.text })
        case .emoji:
            if !p.word.isEmpty { finish(end: " "); page.insert(" ") }
            page.insert(choice.text); last = nil; spaced = false; used(choice.text)
        case .back: takeBack(end: last?.end ?? "")
        case .typed:
            brain.undone(p.word); page.insert(" "); last = nil; spaced = true; tally.words += 1
        case .fix, .other, .next:
            let isPhrase = look.isPhrase && choice.text == look.fix
            for _ in p.word { page.deleteBackward() }
            if isPhrase { page.insert(choice.text); last = (p.word, choice.text, "", []); spaced = false; break }
            page.insert(choice.text + " "); last = nil; spaced = true; tally.words += 1
            brain.finished(choice.text, before: p.words, fresh: p.fresh)
        }
        touches = []; restored = nil
        if shift == .on { shift = .off; autoShift = false }
        busy = false
        setCapitals(); refresh()
    }

    /// Something copied goes in as it is.
    public func paste(_ text: String) {
        busy = true; last = nil; touches = []; restored = nil; spaced = false; swiped = nil; gone = ""
        page?.insert(text)
        busy = false; setCapitals(); refresh()
    }

    public func pressShift(now: Date = Date()) {
        if shift == .locked { shift = .off }
        else if now.timeIntervalSince(shiftAt) < 0.35 { shift = .locked }
        else { shift = shift == .on ? .off : .on }
        shiftAt = now; autoShift = false
        changed()
    }

    public func move(by n: Int) { last = nil; swiped = nil; gone = ""; touches = []; restored = nil; page?.move(by: n) }
}
