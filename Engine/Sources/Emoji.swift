import Foundation

/// The emoji, their groups, and the words that lead to them (emoji.txt, made by tools/build_emoji.py).
public final class Emoji {
    public struct Item { public let text: String; let words: [Substring], calls: [Substring] }
    public let groups: [(name: String, items: [Item])]
    private var called = [Substring: String]()

    public init(path: String) {
        var g = [(name: String, items: [Item])]()
        let all = (try? String(contentsOfFile: path, encoding: .utf8)) ?? ""
        for line in all.split(separator: "\n") {
            if line.hasPrefix("# ") { g.append((String(line.dropFirst(2)), [])); continue }
            let f = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard f.count == 3, !g.isEmpty else { continue }
            let i = Item(text: String(f[0]), words: f[1].split(separator: " "), calls: f[2].split(separator: " "))
            g[g.count - 1].items.append(i)
            for w in i.calls { called[w] = i.text }
        }
        groups = g
    }

    /// The one that goes with a word, English or Franko.
    func goes(with word: String) -> String? { called[Substring(word.lowercased())] }

    /// Every word asked for has to be the beginning of one of its words. Whole words come first.
    public func find(_ asked: String) -> [String] {
        let parts = asked.lowercased().split(separator: " ")
        guard !parts.isEmpty else { return [] }
        var out = [(text: String, score: Int)]()
        for g in groups { for i in g.items {
            var score = 0
            for p in parts {
                if i.calls.contains(p) { score += 3 } else if i.words.contains(p) { score += 2 }
                else if i.calls.contains(where: { $0.hasPrefix(p) }) || i.words.contains(where: { $0.hasPrefix(p) }) { score += 1 }
                else { score = 0; break }
            }
            if score > 0 { out.append((i.text, score)) }
        } }
        return out.enumerated().sorted { ($1.element.score, $0.offset) < ($0.element.score, $1.offset) }.map(\.element.text)
    }
}
