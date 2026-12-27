import Foundation

/// What the keyboard has learned from the person who types on it: their own words, and which word they put after which.
/// It stays in one file on the phone.
public final class Owner {
    struct Word: Codable { var n = 0, day = 0, keep = false, shown: String? = nil }
    struct Saved: Codable { var words: [String: Word] = [:], pairs: [String: [String: Int]] = [:], franko: Float = 0 }

    private(set) var saved = Saved()
    /// Names from the address book and shortcuts from Settings. They come from iOS each time and are never written down.
    public var names: Set<String> = []
    public var shortcuts: [String: String] = [:]
    private let url: URL?
    public private(set) var changed = false
    static let mostWords = 6000, mostPairs = 4000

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

    func typed(_ word: String, after before: String?, franko: Float) {
        let lower = word.lowercased()
        var w = saved.words[lower] ?? Word()
        w.n += 1; w.day = Self.today
        saved.words[lower] = w
        if let before { saved.pairs[before.lowercased(), default: [:]][lower, default: 0] += 1 }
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

    public func forget(_ word: String) {
        let lower = word.lowercased()
        saved.words[lower] = nil; saved.pairs[lower] = nil
        for k in saved.pairs.keys { saved.pairs[k]![lower] = nil }
        changed = true
    }

    public func forgetEverything() { saved = Saved(); changed = true; save() }

    func next(after before: String) -> [(word: String, n: Int)] {
        (saved.pairs[before.lowercased()] ?? [:]).filter { $0.value >= 2 }.map { ($0.key, $0.value) }.sorted { ($0.1, $1.0) > ($1.1, $0.0) }
    }

    func starting(with lower: String) -> [(word: String, n: Int)] {
        saved.words.filter { $0.key.count > lower.count && ($0.value.n >= 2 || $0.value.keep) && $0.key.hasPrefix(lower) }
            .map { ($0.key, $0.value.n) }.sorted { ($0.1, $1.0) > ($1.1, $0.0) }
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
