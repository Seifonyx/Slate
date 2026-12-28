import Foundation

/// Where the finger came down, in keys: x in key widths from the middle of q, y in rows from the row of q.
public struct Touch: Sendable, Equatable {
    public var x: Float, y: Float
    public init(x: Float, y: Float) { self.x = x; self.y = y }
}

/// What the keyboard makes of the word being typed.
public struct Look: Equatable {
    public var typed = ""
    /// What the word becomes when it is finished, or nil to leave it as it is.
    public var fix: String?
    /// Other words for the bar, the best first. Never the typed word or the fix.
    public var others: [String] = []
    /// The fix is something the person wrote for it, not a correction.
    public var isPhrase = false
}

/// Decides what somebody meant. Two languages compete for every word: it is changed only when an English word explains
/// what was typed much better than Franko, a name or a word of the person's own does. Franko itself is never changed.
public final class Brain {
    let file: WordFile
    public let owner: Owner
    /// Franko words in the bar. Without them Franko is left alone all the same.
    public var offersFranko = true
    public init(file: WordFile, owner: Owner) { self.file = file; self.owner = owner }

    /// What the choices weigh, in natural logarithms. Tuned with Engine/Tests.
    struct Weights {
        var margin: Float = 2.2          // how much better a fix has to be than what was typed
        var realWord: Float = 3.2        // the same when an English word was typed (cant, ill)
        var digit: Float = 3.5           // more, when there is a number in it
        var missing: Float = 6.0, missingDouble: Float = 3.8, apostrophe: Float = 0.6
        var extra: Float = 6.2, extraDouble: Float = 3.4, extraBeside: Float = 4.4
        var swapped: Float = 4.4
        var wrong: Float = 8.2, vowel: Float = 5.6, alike: Float = 6.6
        var firstLetter: Float = 1.6
        var space: Float = 4.2
        var name: Float = 4.2            // how rare English words are that no list has
        var newFranko: Float = 1.6       // the same for Franko
    }
    var w = Weights()
    /// For the tests: as if no list of Franko existed.
    var blind = false
    var swipe: Swipe?

    // MARK: Which language

    private func english(_ lower: String) -> Float {
        if let i = file.id(lower) { return max(file.alone(i), -13.5) }
        return max(-40, file.letters(lower, franko: false) - w.name)
    }

    private func franko(_ lower: String) -> Float {
        let new = file.letters(lower, franko: true) - w.newFranko
        if blind { return new }
        if let t = file.frankoTier(lower) { return max(new, [-5.5, -7.8, -9.3, -11][t - 1]) }
        if let t = file.soundTier(lower) { return max(new, [-7.5, -9.5, -11, -12.5][t - 1]) }
        return new
    }

    /// Above 0: this text is more Franko than English. The words closest to the end count most.
    func language(_ words: [String]) -> Float {
        var sum = owner.habit, share: Float = 1
        for word in words.reversed().prefix(6) {
            let lower = word.lowercased()
            let both = max(-3, min(3, franko(lower) - english(lower)))
            sum += both * share * 0.55; share *= 0.8
        }
        return max(-4, min(4, sum))
    }

    // MARK: Slips of the finger

    static let place: [UInt8: Touch] = {
        var p = [UInt8: Touch]()
        for (row, letters) in ["qwertyuiop", "asdfghjkl", "zxcvbnm"].enumerated() {
            for (i, c) in letters.utf8.enumerated() { p[c] = Touch(x: Float(i) + [0, 0.5, 1.5][row], y: Float(row)) }
        }
        for (i, c) in "1234567890".utf8.enumerated() { p[c] = Touch(x: Float(i), y: -1) }
        return p
    }()

    private static func off(_ a: Touch, _ b: Touch) -> Float {
        let dx = (a.x - b.x) / 0.37, dy = (a.y - b.y) / 0.4
        return (dx * dx + dy * dy) / 2
    }

    private static let vowels = Set("aeiou".utf8)
    private static let alike: Set<[UInt8]> = Set(["ck", "cs", "sz", "gj", "iy", "fv", "td", "mn", "bp", "qk"].flatMap { [Array($0.utf8), Array($0.utf8.reversed())] })

    /// How unlikely it is that `c` was meant where `typed` was hit.
    private func slip(_ typed: UInt8, _ touch: Touch?, _ c: UInt8) -> Float {
        var cost = w.wrong
        if Self.vowels.contains(typed) && Self.vowels.contains(c) { cost = w.vowel }
        else if Self.alike.contains([typed, c]) { cost = w.alike }
        guard let a = Self.place[typed], let b = Self.place[c] else { return cost }
        let at = touch ?? a
        return min(cost, max(0, Self.off(at, b) - Self.off(at, a)) + 0.5)
    }

    // MARK: Words that could have been meant

    struct Found { var id: Int, cost: Float, plain: Bool }

    /// Walks the tree of words, letting go of a branch once it has cost more than a word could make up for.
    func meant(_ typed: [UInt8], _ touches: [Touch?]) -> [Found] {
        let n = typed.count
        guard n > 0, n <= 24 else { return [] }
        let limit: Float = n <= 2 ? 5 : n == 3 ? 7 : n == 4 ? 9.5 : n <= 7 ? 12 : 15
        var found = [Int: (Float, Bool)](), top = Float.infinity

        func done(_ node: Int, _ cost: Float, _ plain: Bool) {
            let id = file.wordAt[node]
            guard id != WordFile.none else { return }
            let i = Int(id)
            if cost < found[i]?.0 ?? .infinity { found[i] = (cost, plain) }
            top = min(top, cost - file.alone(i))
        }
        // plain: nothing but apostrophes were added
        func walk(_ node: Int, _ i: Int, _ cost: Float, _ plain: Bool, _ last: UInt8) {
            if cost > limit || cost + Float(file.best[node]) / 8 > top + 7 { return }
            if i == n { done(node, cost, plain) }
            let f = Int(file.first[node])
            for k in f..<(f + Int(file.count[node])) {
                let c = file.label[k]
                if c == 39 {
                    if i < n && typed[i] == 39 { walk(k, i + 1, cost, plain, c) } else { walk(k, i, cost + w.apostrophe, plain, c) }
                    continue
                }
                if i < n {
                    if typed[i] == c { walk(k, i + 1, cost, plain, c) }
                    else { walk(k, i + 1, cost + slip(typed[i], touches[i], c) + (i == 0 ? w.firstLetter : 0), false, c) }
                    if i + 1 < n, typed[i + 1] == c, typed[i] != c, let k2 = file.child(k, typed[i]) {
                        walk(k2, i + 2, cost + w.swapped + (i == 0 ? 0.6 : 0), false, typed[i])
                    }
                }
                // a letter that was left out
                walk(k, i, cost + (c == last ? w.missingDouble : w.missing) + (i == 0 ? w.firstLetter : 0), false, c)
            }
            // a letter too many
            if i < n {
                var c = w.extra
                if i > 0, typed[i] == typed[i - 1] { c = w.extraDouble }
                else if typed[i] == 39 { c = w.apostrophe }
                else if (i > 0 && beside(typed[i], typed[i - 1])) || (i + 1 < n && beside(typed[i], typed[i + 1])) { c = w.extraBeside }
                walk(node, i + 1, cost + c + (i == 0 ? w.firstLetter : 0), false, last)
            }
        }
        walk(0, 0, 0, true, 0)
        return found.map { Found(id: $0.key, cost: $0.value.0, plain: $0.value.1) }
    }

    private func beside(_ a: UInt8, _ b: UInt8) -> Bool {
        guard a != b, let p = Self.place[a], let q = Self.place[b] else { return false }
        return abs(p.x - q.x) <= 1.01 && abs(p.y - q.y) <= 1.01
    }

    // MARK: The decision

    /// `before`: the words of this message before the one being typed. `fresh`: it starts a sentence.
    /// `named`: the person pressed shift for it. Not known: every capital that doesn't start a sentence.
    public func look(_ typed: String, before: [String], fresh: Bool, touches: [Touch?] = [], named: Bool? = nil) -> Look {
        var out = Look(typed: typed)
        let lower = typed.lowercased().replacingOccurrences(of: "\u{2019}", with: "'")
        guard !lower.isEmpty else {
            out.others = next(before: before, fresh: fresh)
            return out
        }
        if let long = owner.phrase(lower) ?? owner.shortcuts[lower] { out.fix = long; out.isPhrase = true; return out }
        let bytes = Array(lower.utf8)
        let plain = bytes.allSatisfy { (97...122).contains($0) || (48...57).contains($0) || $0 == 39 }
        guard plain, bytes.count <= 24, bytes.contains(where: { $0 > 57 }) else { return out }

        let (b, e) = context(before, fresh)
        let z = language(before)
        let en = -log(1 + exp(z)), fr = -log(1 + exp(-z))
        let at = touches.count == bytes.count ? touches : [Touch?](repeating: nil, count: bytes.count)
        let own = file.id(lower), number = bytes.contains { $0 < 58 && $0 != 39 }

        // everything it could be, the best first
        var could = [(text: String, score: Float, plain: Bool, id: Int)]()
        for f in meant(bytes, at) where f.id != own {
            could.append((file.shown(f.id), en - f.cost + file.logp(f.id, after: b, e), f.plain, f.id))
        }
        if bytes.count >= 4, own == nil { could += apart(bytes, b, e).map { ($0.text, $0.score + en, false, -1) } }
        could.sort { $0.score > $1.score }

        // what was typed, taken as it is
        var asEnglish = en + file.letters(lower, franko: false) - w.name
        if let own { asEnglish = max(asEnglish, en + max(file.logp(own, after: b, e), -13.5)) }
        let stays = log(exp(asEnglish) + exp(fr + franko(lower)))

        if let first = could.first, mayChange(typed, lower, bytes, z, own) {
            // in the middle of Franko an English word has to be all the clearer
            var need = (own == nil ? w.margin : w.realWord) + max(0, z) * 0.6
            if number { need += w.digit }
            if z < 1, Self.classics.contains(lower) { need -= 2.5 }
            // a capital in the middle of a sentence was asked for: a name
            if own == nil, typed.first!.isUppercase { need += named ?? !fresh ? 6 : 0.4 }
            let allowed = first.id < 0 || (file.has(first.id, WordFile.Flag.target) && !file.has(first.id, WordFile.Flag.rude))
            // an English word is only ever changed for its apostrophe
            let kind = own == nil || first.plain
            let rival = could.dropFirst().first { $0.id != first.id }?.score ?? -99
            if allowed, kind, first.score - stays > need, first.score - rival > 0.35 { out.fix = cased(first.text, like: typed) }
        }
        if out.fix == nil, let own, typed == lower, !owner.refuses(lower) {
            // i, monday, egypt
            let s = file.shown(own)
            if s != lower, file.has(own, WordFile.Flag.target), z < 0.8, file.frankoTier(lower) == nil || lower == "i" { out.fix = s }
        }

        // the bar: words that go on from here, then the ones that could have been meant
        var bar = [(String, Float)]()
        for c in could.prefix(4) where c.id < 0 || !file.has(c.id, WordFile.Flag.rude) { bar.append((cased(c.text, like: typed), c.score)) }
        for c in longer(lower, b, e) { bar.append((cased(c.text, like: typed), c.score + en - 1.2)) }
        for (word, n) in owner.starting(with: lower).filter({ offers($0.word) }).prefix(4) { bar.append((cased(word, like: typed), -7 + log(Float(min(n, 40))))) }
        if offersFranko, !number || bytes.count > 1 {
            var k = 0
            for (tier, word) in file.frankoWords where word.utf8.count > bytes.count && word.hasPrefix(lower) {
                bar.append((cased(word, like: typed), fr + [-6.5, -8.5, -10][tier - 1])); k += 1
                if k == 6 { break }
            }
        }
        let ranked = bar.sorted { $0.1 > $1.1 }.map { (owner.written($0.0.lowercased()).map { cased($0, like: typed) } ?? $0.0, $0.1) }
        for (word, _) in ranked where word != typed && word != out.fix && !out.others.contains(word) {
            out.others.append(word)
            if out.others.count == 3 { break }
        }
        return out
    }

    /// Slips everybody makes in English and nobody writes in Franko.
    private static let classics = Set("teh hte adn tihs thsi waht jsut yuo wnat konw knwo liek thier wiht whcih becuase ahve hvae frmo abotu coudl woudl shoudl".split(separator: " ").map(String.init))

    /// The words that are left alone whatever they look like.
    private func mayChange(_ typed: String, _ lower: String, _ bytes: [UInt8], _ z: Float, _ own: Int?) -> Bool {
        if owner.knows(lower) || owner.refuses(lower) || lower == "i" { return false }
        // NATO, iPhoneX: capitals that somebody chose
        if typed.dropFirst().contains(where: \.isUppercase) { return false }
        // heyyy, looool
        var long: Int?
        for i in 2..<max(2, bytes.count) where long == nil && bytes[i] == bytes[i - 1] && bytes[i] == bytes[i - 2] { long = i }
        if let three = long {
            // but inteeesting is a slip: nothing is left of it without the long letter
            var short = [UInt8]()
            for b in bytes where short.last != b { short.append(b) }
            var double = short
            if let at = short.firstIndex(of: bytes[three]) { double.insert(bytes[three], at: at) }
            let real = { (b: [UInt8]) in let s = String(decoding: b, as: UTF8.self); return self.file.id(s) != nil || self.file.frankoTier(s) != nil }
            if bytes.count < 7 || three >= bytes.count - 2 || real(short) || real(double) { return false }
        }
        if bytes.count < 2 { return false }
        // Sami's, the kids'
        if own == nil, lower.hasSuffix("'s") || lower.hasSuffix("'") { return false }
        if blind { return !bytes.contains { $0 < 58 && $0 != 39 } }
        // Franko that is known, or sounds like it
        if let t = file.frankoTier(lower), t < 4 || bytes.count > 3 { return false }
        if let t = file.soundTier(lower), own == nil, t < 4 ? z > -1.2 : z > 0 { return false }
        // 3ndk, 2oltlo: a number at the start or two of them, and it is Franko
        let digits = lower.filter(\.isNumber)
        if !digits.isEmpty, digits.count > 1 || lower.first!.isNumber || lower.last!.isNumber || z > -0.5 { return false }
        return true
    }

    /// thankyou, alot, goodnmorning
    private func apart(_ bytes: [UInt8], _ b: Int?, _ e: Int?) -> [(text: String, score: Float)] {
        var out = [(text: String, score: Float)]()
        let below = Set("cvbnm".utf8)
        func try2(_ l: ArraySlice<UInt8>, _ r: ArraySlice<UInt8>, _ cost: Float) {
            guard l.count > 1 || l.first == 97 || l.first == 105, r.count > 1,
                  let x = file.id(String(decoding: l, as: UTF8.self)), let y = file.id(String(decoding: r, as: UTF8.self)),
                  file.follows(x, y) else { return }
            out.append((file.shown(x) + " " + file.shown(y), file.logp(x, after: b, e) + file.logp(y, after: x, b) - cost))
        }
        for i in 1..<bytes.count {
            try2(bytes[..<i], bytes[i...], w.space)
            if i < bytes.count - 1, below.contains(bytes[i]) { try2(bytes[..<i], bytes[(i + 1)...], w.space + 1.5) }
        }
        return out.max { $0.score < $1.score }.map { [$0] } ?? []
    }

    /// English words that start with these letters.
    private func longer(_ lower: String, _ b: Int?, _ e: Int?) -> [(text: String, score: Float)] {
        var node = 0
        for c in lower.utf8 { guard let k = file.child(node, c) else { return [] }; node = k }
        // always go on with the branch whose best word is the most common
        var open = [(node, file.best[node])], out = [(Int, Float)](), steps = 0
        while !open.isEmpty, out.count < 24, steps < 900 {
            steps += 1
            let i = open.indices.min { open[$0].1 < open[$1].1 }!
            let (at, _) = open.remove(at: i)
            if at != node, file.wordAt[at] != WordFile.none {
                let id = Int(file.wordAt[at])
                if !file.has(id, WordFile.Flag.rude), file.has(id, WordFile.Flag.target) { out.append((id, file.logp(id, after: b, e))) }
            }
            let f = Int(file.first[at])
            for k in f..<(f + Int(file.count[at])) { open.append((k, file.best[k])) }
            if open.count > 60 { open.sort { $0.1 < $1.1 }; open.removeLast(open.count - 40) }
        }
        return out.sorted { $0.1 > $1.1 }.prefix(4).map { (file.shown($0.0), $0.1) }
    }

    /// Nothing typed yet: what probably comes.
    private func next(before: [String], fresh: Bool) -> [String] {
        var out = [String]()
        func add(_ s: String) { let t = fresh ? Self.capital(s) : s; if out.count < 3, !out.contains(t) { out.append(t) } }
        let z = language(before), inFranko = z >= 0.6
        // how this person goes on: after the last two words, after the last one, after one that sounds like it
        for k in keys(before, fresh) { for (word, _) in owner.next(after: k).filter({ offers($0.word) }).prefix(3) where out.count < (inFranko ? 3 : 2) { add(file.id(word).map(file.shown) ?? word) } }
        if inFranko, offersFranko {
            for w in fresh ? Starters.first : before.last.flatMap({ Starters.after[Franko.skeleton($0.lowercased())] }) ?? [] { add(w) }
        }
        // English guesses would only be in the way of somebody writing Franko
        if !inFranko {
            let (b, e) = context(before, fresh)
            if let b { for (id, _) in file.next(after: b, e, 5) { add(file.shown(id)) } }
        }
        return out
    }

    private func offers(_ word: String) -> Bool {
        if offersFranko { return true }
        let lower = word.lowercased()
        return file.id(lower) != nil || file.frankoTier(lower) == nil && file.soundTier(lower) == nil && english(lower) >= franko(lower)
    }

    /// Under what the next word is learned and looked up, the closest first.
    private func keys(_ before: [String], _ fresh: Bool) -> [String] {
        guard !fresh, let last = before.last?.lowercased() else { return ["^"] }
        var k = [last]
        if before.count > 1 { k.insert(before[before.count - 2].lowercased() + " " + last, at: 0) }
        if file.id(last) == nil { k.append("~" + Franko.skeleton(last)) }
        return k
    }

    func context(_ before: [String], _ fresh: Bool) -> (Int?, Int?) {
        if fresh { return (file.start, nil) }
        let ids = before.suffix(2).map { file.id($0.lowercased().replacingOccurrences(of: "\u{2019}", with: "'")) }
        return (ids.last ?? nil, ids.count == 2 ? ids[0] : nil)
    }

    static func capital(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst() }

    private func cased(_ word: String, like typed: String) -> String {
        if typed.count > 1, typed == typed.uppercased(), typed.contains(where: \.isLetter), typed.contains(where: \.isUppercase) { return word.uppercased() }
        return typed.first?.isUppercase == true ? Self.capital(word) : word
    }

    // MARK: Learning

    /// A word was finished and stays as it is.
    public func finished(_ word: String, before: [String], fresh: Bool) {
        let lower = word.lowercased()
        guard word.count <= 24, word.contains(where: \.isLetter), !word.contains(where: { !$0.isLetter && !$0.isNumber && $0 != "'" && $0 != "\u{2019}" }) else { return }
        // a long number with a letter in it is a code, not a word
        guard word.filter(\.isNumber).count <= 3 else { return }
        owner.typed(word, after: keys(before, fresh), franko: max(-1, min(1, franko(lower) - english(lower))))
    }

    /// A correction was taken back: this word is never corrected again.
    public func undone(_ word: String) { owner.keep(word) }
    /// The correction was deleted: this word is left alone from now on, without being offered as a word.
    func refuse(_ word: String) { owner.refuse(word) }
}
