import Foundation

/// What the keyboard has learned from the person who types on it: their own words, and which word they put after which.
/// It stays in one file on the phone.
public final class Owner {
    struct Word: Codable { var n = 0, day = 0, keep = false, shown: String? = nil }
    struct Saved: Codable { var words: [String: Word] = [:], pairs: [String: [String: Int]] = [:], franko: Float = 0
        /// Words whose correction was taken back or deleted, with the day: they are left alone.
        var refused: [String: Int] = [:]
        /// Something short that stands for something long.
        var phrases: [String: String] = [:]
        init() {}
        /// What an older version saved doesn't have everything, and must not be lost for it.
        init(from d: Decoder) throws {
            let c = try d.container(keyedBy: CodingKeys.self)
            words = try c.decodeIfPresent([String: Word].self, forKey: .words) ?? [:]
            pairs = try c.decodeIfPresent([String: [String: Int]].self, forKey: .pairs) ?? [:]
            franko = try c.decodeIfPresent(Float.self, forKey: .franko) ?? 0
            refused = try c.decodeIfPresent([String: Int].self, forKey: .refused) ?? [:]
            phrases = try c.decodeIfPresent([String: String].self, forKey: .phrases) ?? [:]
        }
    }

    private(set) var saved = Saved()
    /// Names from the address book and shortcuts from Settings. They come from iOS each time and are never written down.
    public var names: Set<String> = []
    public var shortcuts: [String: String] = [:]
    private let url: URL?
    public private(set) var changed = false
    static let mostWords = 6000, mostPairs = 6000, mostRefused = 800

    public init(url: URL?) {
        self.url = url
        if let url, let d = try? Data(contentsOf: url), let s = try? JSONDecoder().decode(Saved.self, from: d) { saved = s }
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
        w.n += 1; w.day = Self.today
        saved.words[lower] = w
        for b in before { saved.pairs[b, default: [:]][lower, default: 0] += 1 }
        saved.franko = max(-1.5, min(1.5, saved.franko * 0.99 + franko * 0.015))
        changed = true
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
        save()
    }

    /// The person's own words, the ones used most first; then those that are only never corrected.
    public var mine: [(word: String, isLeftAlone: Bool)] {
        let known = saved.words.filter { $0.value.keep || $0.value.n >= 3 }.sorted { ($0.value.n, $1.key) > ($1.value.n, $0.key) }
        return known.map { ($0.value.shown ?? $0.key, saved.refused[$0.key] != nil) }
            + saved.refused.keys.filter { k in !(saved.words[k].map { $0.keep || $0.n >= 3 } ?? false) }.sorted().map { ($0, true) }
    }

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
        saved.words[lower] = nil; saved.refused[lower] = nil; doubts.remove(lower)
        for k in saved.pairs.keys {
            if k.split(separator: " ").contains(Substring(lower)) { saved.pairs[k] = nil } else { saved.pairs[k]![lower] = nil }
        }
        changed = true
    }

    /// Everything it learned. The phrases somebody wrote stay.
    public func forgetEverything() { let p = saved.phrases; saved = Saved(); saved.phrases = p; doubts = []; changed = true; save() }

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
