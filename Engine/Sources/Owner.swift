import Foundation

/// What the keyboard has learned from the person who types on it: their own words, and which word they put after which.
/// It stays in one file on the phone.
public final class Owner {
    struct Word: Codable { var n = 0, day = 0, keep = false, shown: String? = nil, added: Bool? = nil }
    struct Saved: Codable { var words: [String: Word] = [:], pairs: [String: [String: Int]] = [:], franko: Float = 0
        /// Words whose correction was taken back or deleted, with the day: they are left alone.
        var refused: [String: Int] = [:]
        /// Something short that stands for something long.
        var phrases: [String: String] = [:]
        /// For each key how far from its middle the finger lands: how often, and the sums across and down. Nothing about what was typed.
        var fingers: [String: [Float]] = [:]
        init() {}
        /// What an older version saved doesn't have everything, and must not be lost for it.
        init(from d: Decoder) throws {
            let c = try d.container(keyedBy: CodingKeys.self)
            words = try c.decodeIfPresent([String: Word].self, forKey: .words) ?? [:]
            pairs = try c.decodeIfPresent([String: [String: Int]].self, forKey: .pairs) ?? [:]
            franko = try c.decodeIfPresent(Float.self, forKey: .franko) ?? 0
            refused = try c.decodeIfPresent([String: Int].self, forKey: .refused) ?? [:]
            phrases = try c.decodeIfPresent([String: String].self, forKey: .phrases) ?? [:]
            fingers = (try c.decodeIfPresent([String: [Float]].self, forKey: .fingers) ?? [:]).filter { $0.value.count == 3 && $0.value.allSatisfy(\.isFinite) }
        }
    }

    private(set) var saved = Saved()
    /// Names from the address book and shortcuts from Settings. They come from iOS each time and are never written down.
    public var names: Set<String> = []
    public var shortcuts: [String: String] = [:]
    private let url: URL?
    public private(set) var changed = false
    static let mostWords = 6000, mostPairs = 6000, mostRefused = 800

    /// Where this person's fingers land on each key, seen from its middle.
    public private(set) var lean = [UInt8: Touch]()
    /// All words typed so far.
    private(set) var total = 0

    public init(url: URL?) {
        self.url = url
        if let url, let d = try? Data(contentsOf: url), let s = try? JSONDecoder().decode(Saved.self, from: d) { saved = s }
        total = saved.words.values.reduce(0) { $0 + $1.n }; findLean()
    }

    /// Typed three times and left that way, or put back after a correction: it is a word.
    func knows(_ lower: String) -> Bool {
        if names.contains(lower) { return true }
        guard let w = saved.words[lower] else { return false }
        return w.keep || w.n >= 3
    }

    func count(_ lower: String) -> Int { saved.words[lower]?.n ?? 0 }

    /// How much more Franko than English this person writes, from -1.5 to 1.5.
    var habit: Float { saved.franko }

    /// `before`: every way to look up what comes next: the last word, the last two, how the last one sounds.
    func typed(_ word: String, after before: [String], franko: Float) {
        let lower = word.lowercased()
        var w = saved.words[lower] ?? Word()
        w.n += 1; w.day = Self.today; total += 1
        saved.words[lower] = w
        for b in before { saved.pairs[b, default: [:]][lower, default: 0] += 1 }
        saved.franko = max(-1.5, min(1.5, saved.franko * 0.99 + franko * 0.015))
        changed = true
    }

    /// It was a slip after all, and is put right.
    func untyped(_ word: String) {
        let lower = word.lowercased()
        guard var w = saved.words[lower], w.n > 0 else { return }
        w.n -= 1; total -= 1; changed = true
        saved.words[lower] = w.n == 0 && !w.keep ? nil : w
    }

    /// What this person makes of ln p of a word: their own words are likelier.
    func likely(_ lower: String, _ p: Float, after last: [String: Int]?, _ seen: Int) -> Float {
        guard total > 0, let n = saved.words[lower]?.n, n > 0 else { return p }
        let t = Float(total), a = 0.25 * t / (t + 1500), s = Float(seen), b = last == nil ? 0 : 0.35 * s / (s + 8)
        return log(max(1e-12, (1 - a - b) * exp(p) + a * Float(n) / t + (s > 0 ? b * Float(last?[lower] ?? 0) / s : 0)))
    }
    func following(_ before: String?) -> ([String: Int], Int)? {
        guard let before, let d = saved.pairs[before.lowercased()] else { return nil }
        return (d, d.values.reduce(0, +))
    }

    // MARK: Fingers

    /// The word is right: so its letters were meant, and this is where the finger went for them.
    func touched(_ word: [UInt8], _ at: [Touch?]) {
        guard word.count == at.count else { return }
        var any = false
        for (c, t) in zip(word, at) {
            guard let t, let p = Brain.place[c], abs(t.x - p.x) < 0.9, abs(t.y - p.y) < 0.9 else { continue }
            let k = String(UnicodeScalar(c)); var f = saved.fingers[k] ?? [0, 0, 0]
            // the last hundred or two count, so that it follows a new way of holding the phone
            if f[0] >= 150 { f = f.map { $0 * 0.98 } }
            f[0] += 1; f[1] += t.x - p.x; f[2] += t.y - p.y
            saved.fingers[k] = f; any = true
        }
        if any { findLean(); changed = true }
    }
    private func findLean() {
        let sum = saved.fingers.values.reduce(into: [Float](repeating: 0, count: 3)) { s, f in for i in 0..<3 { s[i] += f[i] } }
        lean = [:]
        guard sum[0] > 0 else { return }
        // a key hit seldom leans as all of them do, and with few touches in all nothing leans
        let x = sum[1] / (sum[0] + 40), y = sum[2] / (sum[0] + 40)
        for c in Brain.place.keys {
            let f = saved.fingers[String(UnicodeScalar(c))] ?? [0, 0, 0], n = f[0] + 25
            lean[c] = Touch(x: max(-0.25, min(0.25, (f[1] + 25 * x) / n)), y: max(-0.25, min(0.25, (f[2] + 25 * y) / n)))
        }
    }

    /// The person wants this word exactly so.
    func keep(_ word: String) {
        let lower = word.lowercased()
        saved.words[lower, default: Word()].keep = true
        saved.words[lower]!.day = Self.today
        changed = true
    }

    // MARK: What the person decides

    /// Deleted after a correction, and not typed again yet.
    var doubts = Set<String>()
    /// The word is left as it was typed.
    func refuses(_ lower: String) -> Bool { saved.refused[lower] != nil || doubts.contains(lower) }
    func refuse(_ word: String) {
        doubts.remove(word.lowercased())
        saved.refused[word.lowercased()] = Self.today
        if saved.refused.count > Self.mostRefused, let old = saved.refused.min(by: { $0.value < $1.value }) { saved.refused[old.key] = nil }
        changed = true
    }

    public func add(_ word: String) {
        let w = word.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...24).contains(w.count), !w.contains(where: \.isWhitespace) else { return }
        keep(w)
        saved.words[w.lowercased()]!.shown = w == w.lowercased() ? nil : w
        saved.words[w.lowercased()]!.added = true
        save()
    }

    /// The person's own words, the ones used most first; then those that are only never corrected.
    public enum Mine { case added, learned, leftAlone }
    public var mine: [(word: String, kind: Mine)] {
        let known = saved.words.filter { $0.value.keep || $0.value.n >= 3 }.sorted { ($0.value.n, $1.key) > ($1.value.n, $0.key) }
        return known.map { ($0.value.shown ?? $0.key, $0.value.added == true || $0.value.shown != nil ? .added : $0.value.keep || saved.refused[$0.key] != nil ? .leftAlone : .learned) }
            + saved.refused.keys.filter { k in !(saved.words[k].map { $0.keep || $0.n >= 3 } ?? false) }.sorted().map { ($0, .leftAlone) }
    }

    /// The words that were added by hand: a slip in one of them is put right.
    var added: [(word: String, n: Int)] { saved.words.filter { $0.value.added == true || $0.value.shown != nil }.map { ($0.key, $0.value.n) } }

    /// As the person writes it: Zamalek.
    func written(_ lower: String) -> String? { saved.words[lower]?.shown }

    public var phrases: [(short: String, long: String)] { saved.phrases.sorted { $0.key < $1.key }.map { ($0.key, $0.value) } }
    func phrase(_ lower: String) -> String? { saved.phrases[lower] }
    /// False if the short one can't be typed as one word.
    @discardableResult public func setPhrase(_ short: String, _ long: String?) -> Bool {
        let s = short.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard (1...24).contains(s.count), s.allSatisfy({ $0.isLetter || $0.isNumber }) else { return false }
        if let long, long.isEmpty || long == s { return false }
        saved.phrases[s] = long.map { String($0.prefix(2000)) }; changed = true; save()
        return true
    }

    public func forget(_ word: String) {
        let lower = word.lowercased()
        total -= saved.words[lower]?.n ?? 0
        saved.words[lower] = nil; saved.refused[lower] = nil; doubts.remove(lower)
        for k in saved.pairs.keys {
            if k.split(separator: " ").contains(Substring(lower)) { saved.pairs[k] = nil } else { saved.pairs[k]![lower] = nil }
        }
        changed = true
    }

    /// Everything it learned. The phrases somebody wrote stay.
    public func forgetEverything() { let p = saved.phrases; saved = Saved(); saved.phrases = p; doubts = []; total = 0; findLean(); changed = true; save() }

    func next(after before: String) -> [(word: String, n: Int)] {
        (saved.pairs[before] ?? [:]).filter { $0.value >= 2 }.map { ($0.key, $0.value) }.sorted { ($0.1, $1.0) > ($1.1, $0.0) }
    }

    func starting(with lower: String) -> [(word: String, n: Int)] {
        saved.words.filter { $0.key.count > lower.count && ($0.value.n >= 2 || $0.value.keep) && $0.key.hasPrefix(lower) }
            .map { ($0.value.shown ?? $0.key, $0.value.n) }.sorted { ($0.1, $1.0) > ($1.1, $0.0) }
    }

    /// The person's own words, for swiping.
    var frequent: [(word: String, n: Int)] { saved.words.filter { $0.value.n >= 2 || $0.value.keep }.map { ($0.key, $0.value.n + 1) } }

    public var wordCount: Int { saved.words.count }

    /// Writes the file if there is anything new. Words seen once long ago make room first.
    public func save() {
        guard changed else { return }
        if saved.words.count > Self.mostWords {
            let today = Self.today
            let worth = { (w: Word) in (w.keep ? 1000 : 0) + min(w.n, 50) * 4 - (today - w.day) }
            for (k, _) in saved.words.sorted(by: { worth($0.value) < worth($1.value) }).prefix(saved.words.count - Self.mostWords * 9 / 10) {
                saved.words[k] = nil; saved.pairs[k] = nil
            }
        }
        if saved.pairs.count > Self.mostPairs {
            for (k, _) in saved.pairs.sorted(by: { $0.value.values.reduce(0, +) < $1.value.values.reduce(0, +) })
                .prefix(saved.pairs.count - Self.mostPairs * 9 / 10) { saved.pairs[k] = nil }
        }
        changed = false
        guard let url, let d = try? JSONEncoder().encode(saved) else { return }
        #if os(Linux)
        try? d.write(to: url, options: .atomic)
        #else
        try? d.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #endif
    }

    static var today: Int { Int(Date().timeIntervalSince1970 / 86400) }
}
