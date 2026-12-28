import Foundation

/// Reads a word from the line a finger drew over the keys.
///
/// Every word that begins near where the line began and ends near where it ended is drawn in thought, key by key, and
/// compared with it: does the line pass each letter in turn, and does it stay near the straight way between them? How
/// likely the word is here, in English or in Franko, decides between words that look alike on the keys (put, pot, pit).
final class Swipe {
    struct Entry { let word: String, keys: [UInt8], english: Int?, tier: Int }

    private let file: WordFile
    private var byEnds = [UInt16: [Int32]]()
    private var entries = [Entry]()
    private static let steps = 40
    static var perLetter: Float = 0.8

    init(file: WordFile) {
        self.file = file
        entries.reserveCapacity(26000)
        var known = Set<String>()
        for (tier, w) in file.frankoWords where !known.contains(w) { known.insert(w); add(w, file.id(w), tier) }
        var n = 0
        for id in 0..<file.words where n < 24000 {
            if file.has(id, WordFile.Flag.rude) || !file.has(id, WordFile.Flag.target) && file.alone(id) < -11 { continue }
            let w = file.shown(id), lower = w.lowercased()
            if known.contains(lower) { continue }
            add(w, id, 0); n += 1
        }
    }

    /// The letters as the finger passes them: no apostrophes, and a double letter is one stop.
    static func stops(_ word: String) -> [UInt8] {
        var k = [UInt8]()
        for c in word.lowercased().utf8 where c != 39 {
            guard Brain.place[c] != nil else { return [] }
            if k.last != c { k.append(c) }
        }
        return k
    }

    private func add(_ w: String, _ id: Int?, _ tier: Int) {
        let k = Self.stops(w)
        guard k.count > 1 else { return }
        byEnds[UInt16(k[0]) << 8 | UInt16(k[k.count - 1]), default: []].append(Int32(entries.count))
        entries.append(Entry(word: w, keys: k, english: id, tier: tier))
    }

    static func length(_ p: [Touch]) -> Float {
        var s: Float = 0
        for i in 1..<max(1, p.count) { s += hypot(p[i].x - p[i - 1].x, p[i].y - p[i - 1].y) }
        return s
    }

    /// The same line in `n` points at equal distances.
    static func even(_ p: [Touch], _ n: Int) -> [Touch] {
        guard p.count > 1 else { return Array(repeating: p.first ?? Touch(x: 0, y: 0), count: n) }
        let step = length(p) / Float(n - 1)
        guard step > 0 else { return Array(repeating: p[0], count: n) }
        var out = [p[0]], gone: Float = 0, i = 1, at = p[0]
        while out.count < n, i < p.count {
            let d = hypot(p[i].x - at.x, p[i].y - at.y)
            if gone + d >= step, d > 0 {
                let t = (step - gone) / d
                at = Touch(x: at.x + (p[i].x - at.x) * t, y: at.y + (p[i].y - at.y) * t)
                out.append(at); gone = 0
            } else { gone += d; at = p[i]; i += 1 }
        }
        while out.count < n { out.append(p[p.count - 1]) }
        return out
    }

    /// How badly a line fits the stops of a word, or nil if it can't be it.
    private func misfit(_ line: [Touch], _ long: Float, _ keys: [UInt8], _ best: Float) -> Float? {
        let stops = keys.map { Brain.place[$0]! }
        let own = Self.length(stops)
        if own > long * 1.75 + 1.2 || own < long * 0.5 - 1 { return nil }
        // each letter in its turn, as near to the line as it gets: the cheapest way through
        let n = line.count
        var row = [Float](repeating: 0, count: n)
        for (k, s) in stops.enumerated() {
            var least = Float.infinity
            for i in 0..<n {
                least = min(least, k == 0 ? (i == 0 ? 0 : .infinity) : row[i])
                let dx = line[i].x - s.x, dy = (line[i].y - s.y) * 1.1
                row[i] = least + (dx * dx + dy * dy)
            }
        }
        // every letter passed costs a little for a finger that trembles: without this, kda would beat keda
        let letters = row[n - 1] * 3.2 - Float(keys.count) * Self.perLetter
        if letters > best + 14 { return nil }
        // and the way between them
        let way = Self.even(stops, n)
        var off: Float = 0
        for i in 0..<n { let dx = line[i].x - way[i].x, dy = line[i].y - way[i].y; off += dx * dx + dy * dy }
        return letters + off / Float(n) * 7 + abs(own - long) * 0.35
    }

    /// The words it could be, the best first.
    func read(_ path: [Touch], own: [(word: String, n: Int)], score: (Entry) -> Float) -> [(word: String, score: Float)] {
        guard path.count > 1, let a = path.first, let b = path.last else { return [] }
        let long = Self.length(path), line = Self.even(path, Self.steps)
        func near(_ p: Touch) -> [UInt8] {
            Brain.place.filter { hypot($0.value.x - p.x, $0.value.y - p.y) < 1.45 }.map(\.key)
        }
        var out = [(word: String, score: Float)](), least = Float.infinity
        func weigh(_ e: Entry, _ s: Float?) {
            guard let m = misfit(line, long, e.keys, least) else { return }
            least = min(least, m)
            out.append((e.word, (s ?? score(e)) - m))
        }
        let ends = near(b)
        for s in near(a) { for e in ends { for i in byEnds[UInt16(s) << 8 | UInt16(e)] ?? [] { weigh(entries[Int(i)], nil) } } }
        for (w, n) in own {
            let k = Self.stops(w)
            if k.count > 1 { weigh(Entry(word: w, keys: k, english: nil, tier: 0), -7.5 + log(Float(min(n, 40)))) }
        }
        out.sort { $0.score > $1.score }
        var seen = Set<String>(), top = [(word: String, score: Float)]()
        for o in out where seen.insert(o.word.lowercased()).inserted { top.append(o); if top.count == 4 { break } }
        return top
    }
}

extension Brain {
    /// The words a swipe could mean, with the capitals as they are written.
    public func swiped(_ path: [Touch], before: [String], fresh: Bool) -> [String] {
        if swipe == nil { swipe = Swipe(file: file) }
        let (b, e) = context(before, fresh), z = language(before)
        let en = -log(1 + exp(z)), fr = -log(1 + exp(-z))
        return swipe!.read(path, own: owner.frequent) { w in
            var s = -Float.infinity
            if let id = w.english { s = en + self.file.logp(id, after: b, e) }
            if w.tier > 0 { s = max(s, fr + [-5.5, -7.8, -9.3][min(3, w.tier) - 1]) }
            return s
        }.map(\.word)
    }

    /// Builds what swiping needs, away from the first swipe.
    public func warmUp() { if swipe == nil { swipe = Swipe(file: file) } }
    /// The same without holding up a key: it only reads the file, which never changes.
    public func warmUpAside() {
        guard swipe == nil else { return }
        let file = self.file
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let s = Swipe(file: file)
            DispatchQueue.main.async { [weak self] in if let self, self.swipe == nil { self.swipe = s } }
        }
    }
    public func coolDown() { swipe = nil }
}
