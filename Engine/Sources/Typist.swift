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
    public var correct = true, fullStop = true, sound = true, tap = true
    public init() {}
}

/// Turns keys into text: finishes words, corrects them, takes a correction back.
public final class Typist {
    public enum Shift: Equatable { case off, on, locked }
    public struct Choice: Equatable {
        public enum Kind { case typed, fix, other, next, back }
        public var text: String, kind: Kind
    }
    /// Only numbers, never words: the proof that it works.
    public struct Tally: Codable, Equatable { public var words = 0, fixed = 0, takenBack = 0; public init() {} }

    public let brain: Brain
    public weak var page: Page?
    public var field = Field() { didSet { if field != oldValue { arrived() } } }
    public var options = Options()
    public private(set) var shift = Shift.off
    public private(set) var choices = [Choice]()
    public var tally = Tally()
    public var changed: () -> Void = {}

    private var touches = [Touch?]()
    private var look = Look()
    private var last: (typed: String, now: String, end: String)?   // the correction just made
    private var restored: String?                                  // a word whose correction was taken back
    private var spaced = false                                     // the space came with a chosen word
    private var spaceAt = Date.distantPast
    private var shiftAt = Date.distantPast
    private var autoShift = false
    private var named = false                                      // the word's capital was asked for
    private var busy = false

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
        if let c = rest.last, !c.isWhitespace, !"([{\"\u{201C}\u{2018}*_~.,!?:;\u{2026}".contains(c) && !c.unicodeScalars.contains(where: \.properties.isEmojiPresentation) { p.exact = true }
        // www.site, name.surname
        if let c = rest.last, c == ".", !p.word.isEmpty { p.exact = true }
        let end = rest.trimmingCharacters(in: .whitespaces)
        p.fresh = end.isEmpty || ".!?\u{2026}\n\u{061F}".contains(end.last!)
        p.words = rest.suffix(160).split { !Self.isWord($0) }.suffix(8).map(String.init)
        // the first of them may be cut in half
        if rest.count > 160, p.words.count > 1 { p.words.removeFirst() }
        return p
    }

    private var inWord: Bool { page?.after.first.map(Self.isWord) ?? false }

    /// The cursor is somewhere new, or the field is.
    public func arrived() {
        if busy { return }
        if let l = last, !(page?.before.hasSuffix(l.now + l.end) ?? false) { last = nil }
        if !(page?.before.hasSuffix(" ") ?? false) { spaced = false }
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
        if !field.exact, !p.exact, !inWord {
            look = brain.look(p.word, before: p.words, fresh: p.fresh, touches: touches, named: named)
            if !options.correct || !field.corrects || restored == p.word { if let f = look.fix { look.others.insert(f, at: 0); look.fix = nil } }
            if let l = last { choices = [Choice(text: l.typed, kind: .back)] }
            if let f = look.fix {
                choices = [Choice(text: p.word, kind: .typed), Choice(text: f, kind: .fix)] + look.others.prefix(1).map { Choice(text: $0, kind: .other) }
            } else {
                choices += look.others.prefix(3 - choices.count).map { Choice(text: $0, kind: p.word.isEmpty ? .next : .other) }
            }
        }
        changed()
    }

    // MARK: Keys

    public func type(_ text: String, touch: Touch? = nil) {
        guard let page else { return }
        busy = true
        if text.count == 1, Self.isWord(text.first!) {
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
        busy = true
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
        let p = place()
        defer { touches = []; restored = nil }
        guard !p.word.isEmpty, !field.exact, !p.exact, !inWord else { return }
        tally.words += 1
        if restored == p.word { brain.undone(p.word) }
        else if options.correct, field.corrects, !"@_/\\=".contains(end) {  // teh@..., teh_... are names of something
            let l = look.typed == p.word ? look : brain.look(p.word, before: p.words, fresh: p.fresh, touches: touches, named: named)
            if let f = l.fix, f != p.word {
                for _ in p.word { page.deleteBackward() }
                page.insert(f)
                if f.lowercased() != p.word.lowercased() { tally.fixed += 1 }
                last = (p.word, f, end)
                return
            }
        }
        brain.finished(p.word, before: p.words, fresh: p.fresh)
    }

    /// One press of delete. Right after a correction it brings back what was typed.
    public func delete() {
        guard let page else { return }
        busy = true
        if last != nil { takeBack(end: "") }
        else {
            page.deleteBackward()
            if !touches.isEmpty { touches.removeLast() }
            if let r = restored, !place().word.hasPrefix(r) { restored = nil }
        }
        spaced = false; busy = false; spaceAt = .distantPast
        setCapitals(); refresh()
    }

    /// Delete held down for a while.
    public func deleteWord() {
        guard let page else { return }
        busy = true; last = nil
        let text = page.before
        var n = 0, seen = false
        for c in text.reversed() {
            if c.isWhitespace { if seen { break } } else { seen = true }
            n += 1
        }
        for _ in 0..<max(1, n) { page.deleteBackward() }
        touches = []; restored = nil; busy = false
        setCapitals(); refresh()
    }

    private func takeBack(end: String) {
        guard let page, let l = last else { return }
        last = nil
        guard page.before.hasSuffix(l.now + l.end) else { page.deleteBackward(); return }
        for _ in l.now + l.end { page.deleteBackward() }
        page.insert(l.typed + end)
        touches = []; tally.takenBack += 1
        if end.isEmpty { restored = l.typed } else { brain.undone(l.typed) }
    }

    public func choose(_ choice: Choice) {
        guard let page else { return }
        busy = true
        let p = place()
        switch choice.kind {
        case .back: takeBack(end: last?.end ?? "")
        case .typed:
            brain.undone(p.word); page.insert(" "); last = nil; spaced = true; tally.words += 1
        case .fix, .other, .next:
            for _ in p.word { page.deleteBackward() }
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
        busy = true; last = nil; touches = []; restored = nil; spaced = false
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

    public func move(by n: Int) { last = nil; touches = []; restored = nil; page?.move(by: n) }
}
