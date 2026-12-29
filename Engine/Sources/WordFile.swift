import Foundation

/// The words the keyboard comes with (words.bin, made by tools/build_lexicon.py). The file is mapped, not loaded:
/// iOS ends a keyboard that uses too much memory, and only the pages that are looked at count.
public final class WordFile: @unchecked Sendable {
    static let none = UInt32.max
    struct Flag { static let target: UInt8 = 1, proper: UInt8 = 2, rude: UInt8 = 4 }

    private let data: NSData
    let label: UnsafePointer<UInt8>, first: UnsafePointer<UInt32>, count: UnsafePointer<UInt8>
    let wordAt: UnsafePointer<UInt32>, best: UnsafePointer<UInt8>
    private let logp: UnsafePointer<UInt16>, flags: UnsafePointer<UInt8>
    private let offset: UnsafePointer<UInt32>, text: UnsafePointer<UInt8>
    private let pairIndex: UnsafePointer<UInt32>, pairWord: UnsafePointer<UInt32>, pairLogp: UnsafePointer<UInt16>
    private let tripleKey: UnsafePointer<UInt64>, tripleLogp: UnsafePointer<UInt16>, triples: Int
    private let exactKey: UnsafePointer<UInt64>, exactTier: UnsafePointer<UInt8>, exacts: Int
    private let soundKey: UnsafePointer<UInt64>, soundTier: UnsafePointer<UInt8>, sounds: Int
    private let charFranko: UnsafePointer<UInt16>, charEnglish: UnsafePointer<UInt16>
    public let words: Int
    /// Franko words for finishing what was started: (tier, word), the common ones first.
    let frankoWords: [(tier: Int, word: String)]

    public init?(path: String) {
        guard let d = try? NSData(contentsOfFile: path, options: .alwaysMapped), d.length > 400 else { return nil }
        let base = d.bytes
        guard base.loadUnaligned(as: UInt32.self) == 0x3144_424B, base.loadUnaligned(fromByteOffset: 4, as: UInt32.self) == 21 else { return nil }
        var at = [(Int, Int)]()
        for i in 0..<21 {
            let o = Int(base.loadUnaligned(fromByteOffset: 8 + i * 8, as: UInt32.self))
            let n = Int(base.loadUnaligned(fromByteOffset: 12 + i * 8, as: UInt32.self))
            guard o + n <= d.length else { return nil }
            at.append((o, n))
        }
        func section<T>(_ i: Int, _: T.Type) -> UnsafePointer<T> {
            base.advanced(by: at[i].0).assumingMemoryBound(to: T.self)
        }
        data = d
        label = section(0, UInt8.self); first = section(1, UInt32.self); count = section(2, UInt8.self)
        wordAt = section(3, UInt32.self); best = section(4, UInt8.self)
        logp = section(5, UInt16.self); flags = section(6, UInt8.self); words = at[6].1
        offset = section(7, UInt32.self); text = section(8, UInt8.self)
        pairIndex = section(9, UInt32.self); pairWord = section(10, UInt32.self); pairLogp = section(11, UInt16.self)
        tripleKey = section(12, UInt64.self); tripleLogp = section(13, UInt16.self); triples = at[12].1 / 8
        exactKey = section(14, UInt64.self); exactTier = section(15, UInt8.self); exacts = at[15].1
        soundKey = section(16, UInt64.self); soundTier = section(17, UInt8.self); sounds = at[17].1
        charFranko = section(18, UInt16.self); charEnglish = section(19, UInt16.self)
        let list = String(decoding: UnsafeBufferPointer(start: section(20, UInt8.self), count: at[20].1), as: UTF8.self)
        frankoWords = list.split(separator: "\n").map { (Int($0.first!.wholeNumberValue ?? 3), String($0.dropFirst())) }
    }

    /// The word before the first one of a sentence.
    var start: Int { words }

    // MARK: English

    func id(_ lower: String) -> Int? {
        var node = 0
        for c in lower.utf8 {
            guard let k = child(node, c) else { return nil }
            node = k
        }
        return wordAt[node] == Self.none ? nil : Int(wordAt[node])
    }

    func child(_ node: Int, _ c: UInt8) -> Int? {
        let f = Int(first[node])
        for k in f..<(f + Int(count[node])) where label[k] == c { return k }
        return nil
    }

    func shown(_ id: Int) -> String {
        let a = Int(offset[id]), b = Int(offset[id + 1])
        return String(decoding: UnsafeBufferPointer(start: text + a, count: b - a), as: UTF8.self)
    }

    func length(_ id: Int) -> Int { Int(offset[id + 1] - offset[id]) }
    func has(_ id: Int, _ flag: UInt8) -> Bool { flags[id] & flag != 0 }

    /// ln p(word), without what came before.
    func alone(_ id: Int) -> Float { -Float(logp[id]) / 1000 }

    private func pair(_ before: Int, _ id: Int) -> Float? {
        var lo = Int(pairIndex[before]), hi = Int(pairIndex[before + 1])
        let w = UInt32(id), end = hi
        while lo < hi { let m = (lo + hi) / 2; if pairWord[m] < w { lo = m + 1 } else { hi = m } }
        return lo < end && pairWord[lo] == w ? -Float(pairLogp[lo]) / 1000 : nil
    }

    private func triple(_ a: Int, _ b: Int, _ c: Int) -> Float? {
        let key = UInt64(a) << 40 | UInt64(b) << 20 | UInt64(c)
        let i = Self.find(key, tripleKey, triples)
        return i < triples && tripleKey[i] == key ? -Float(tripleLogp[i]) / 1000 : nil
    }

    func follows(_ before: Int, _ id: Int) -> Bool { pair(before, id) != nil }

    /// ln p(word) after the one or two words before it. `before` is nil where they aren't English words.
    func logp(_ id: Int, after before: Int?, _ earlier: Int?) -> Float {
        let p1 = exp(alone(id))
        guard let b = before else { return alone(id) }
        let p2 = pair(b, id).map { exp($0) } ?? 0
        if let a = earlier, a < words, b < words {
            let p3 = triple(a, b, id).map { exp($0) } ?? 0
            return log(0.35 * p3 + 0.4 * p2 + 0.25 * p1)
        }
        return log(0.65 * p2 + 0.35 * p1)
    }

    /// The words that come most after these.
    func next(after before: Int, _ earlier: Int?, _ n: Int) -> [(id: Int, logp: Float)] {
        var top = [(id: Int, logp: Float)]()
        func offer(_ id: Int, _ p: Float) {
            if top.contains(where: { $0.id == id }) || (top.count == n && p <= top[n - 1].logp) { return }
            top.insert((id, p), at: top.firstIndex { $0.logp < p } ?? top.count)
            if top.count > n { top.removeLast() }
        }
        if let a = earlier, a < words, before < words {
            let from = UInt64(a) << 40 | UInt64(before) << 20
            var i = Self.find(from, tripleKey, triples)
            while i < triples, tripleKey[i] >> 20 == from >> 20 {
                offer(Int(tripleKey[i] & 0xFFFFF), log(0.35 * exp(-Float(tripleLogp[i]) / 1000)) + 1); i += 1
            }
        }
        for i in Int(pairIndex[before])..<Int(pairIndex[before + 1]) { offer(Int(pairWord[i]), log(0.4) - Float(pairLogp[i]) / 1000) }
        return top
    }

    // MARK: Franko

    /// 1 (in nearly every chat) to 4 (a form made from a verb or noun), or nil.
    func frankoTier(_ lower: String) -> Int? { Self.tier(Self.fnv(lower), exactKey, exactTier, exacts) }

    /// The same for words that only sound like one in the list. Short ones sound like too much.
    func soundTier(_ lower: String) -> Int? {
        let s = Franko.skeleton(lower)
        return s.utf8.count < 3 ? nil : Self.tier(Self.fnv(s), soundKey, soundTier, sounds)
    }

    /// ln p of these letters in a row, for a word that isn't in any list.
    func letters(_ lower: String, franko: Bool) -> Float {
        let table = franko ? charFranko : charEnglish
        var a = 0, b = 0, sum = 0
        for c in lower.utf8 {
            let i: Int
            switch c {
            case 97...122: i = Int(c) - 96
            case 48...57: i = Int(c) - 21
            case 39: i = 37
            default: return -60
            }
            sum += Int(table[(a * 38 + b) * 38 + i]); a = b; b = i
        }
        sum += Int(table[(a * 38 + b) * 38])
        return -Float(sum) / 1000
    }

    /// The place of a letter in the tables: 0 is the edge of a word.
    static func place(_ c: UInt8) -> Int? {
        switch c { case 97...122: return Int(c) - 96; case 48...57: return Int(c) - 21; case 39: return 37; default: return nil }
    }
    /// ln p of one letter after the two before it.
    func letter(_ c: Int, after a: Int, _ b: Int, franko: Bool) -> Float { -Float((franko ? charFranko : charEnglish)[(a * 38 + b) * 38 + c]) / 1000 }

    // MARK: Looking things up

    private static func find(_ key: UInt64, _ keys: UnsafePointer<UInt64>, _ n: Int) -> Int {
        var lo = 0, hi = n
        while lo < hi { let m = (lo + hi) / 2; if keys[m] < key { lo = m + 1 } else { hi = m } }
        return lo
    }

    private static func tier(_ key: UInt64, _ keys: UnsafePointer<UInt64>, _ tiers: UnsafePointer<UInt8>, _ n: Int) -> Int? {
        let i = find(key, keys, n)
        return i < n && keys[i] == key ? Int(tiers[i]) : nil
    }

    static func fnv(_ s: String) -> UInt64 {
        var h: UInt64 = 0xCBF2_9CE4_8422_2325
        for b in s.utf8 { h = (h ^ UInt64(b)) &* 0x100_0000_01B3 }
        return h
    }
}
