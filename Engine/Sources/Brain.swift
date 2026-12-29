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
        var missing: Float = 5.4, missingDouble: Float = 3.8, apostrophe: Float = 0.6
        var extra: Float = 6.2, extraDouble: Float = 3.4, extraBeside: Float = 4.4
        var swapped: Float = 4.4
        var wrong: Float = 11.5, vowel: Float = 5.6, alike: Float = 6.6
        var firstLetter: Float = 0.8     // more, when the first letter is another one
        var firstGone: Float = 1.6       // and when it is missing or too many: eno isn't no
        var space: Float = 4.2
        var other: Float = 3.4             // for an English word typed instead of the one beside it on the keys
        var back: Float = 0.3            // more, to go back to the word before
        var odds: Float = 0.7            // how much the letters before count for a touch between two keys
        var wide: Float = 0.34, tall: Float = 0.4   // how far from the middle of a key fingers land
        var name: Float = 4.2            // how rare English words are that no list has
        var newFranko: Float = 1.6       // the same for Franko
        static let names: [String: WritableKeyPath<Weights, Float>] = [
            "margin": \.margin, "realWord": \.realWord, "missing": \.missing, "missingDouble": \.missingDouble, "extra": \.extra, "extraDouble": \.extraDouble,
            "extraBeside": \.extraBeside, "swapped": \.swapped, "wrong": \.wrong, "vowel": \.vowel, "alike": \.alike, "firstLetter": \.firstLetter, "firstGone": \.firstGone,
            "space": \.space, "name": \.name, "newFranko": \.newFranko, "other": \.other, "back": \.back, "odds": \.odds, "wide": \.wide, "tall": \.tall]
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

    private func off(_ a: Touch, _ b: Touch) -> Float {
        let dx = (a.x - b.x) / w.wide, dy = (a.y - b.y) / w.tall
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
        guard let at = touch else { return min(cost, max(0, off(a, b) - off(a, a)) + 0.5) }
        return min(cost, max(0, off(at, leaning(c, b)) - off(at, leaning(typed, a))) + 0.5)
    }

    /// The middle of a key, as far as this person's fingers are concerned.
    private func leaning(_ c: UInt8, _ p: Touch) -> Touch { owner.lean[c].map { Touch(x: p.x + $0.x, y: p.y + $0.y) } ?? p }

    /// How likely each letter is to come next, for a touch between two keys. Franko and English both have their say, as much as
    /// the words before are one or the other. The edge of a word (a space, a full stop) is under 0. Nil in a number.
    public func odds(after word: String, before: [String]) -> [UInt8: Float]? {
        let b = Array(word.lowercased().utf8)
        if !b.isEmpty, b.allSatisfy({ (48...57).contains($0) }) { return nil }
        var last = [0, 0]
        for c in b.suffix(2) { guard let i = WordFile.place(c) else { return nil }; last = [last[1], i] }
        // what is typed so far tells more than the words before
        let lower = String(decoding: b, as: UTF8.self)
        var z = language(before)
        if b.count > 1 { z = max(-4, min(4, z + max(-3, min(3, (file.letters(lower, franko: true) - file.letters(lower, franko: false)) * 0.6)))) }
        let en = 1 / (1 + exp(z)), fr = 1 - en
        var out = [UInt8: Float]()
        for c in [UInt8](97...122) + [UInt8](48...57) + [0] {
            let i = c == 0 ? 0 : WordFile.place(c)!
            out[c] = log(en * exp(file.letter(i, after: last[0], last[1], franko: false)) + fr * exp(file.letter(i, after: last[0], last[1], franko: true)) + 1e-4) * w.odds
        }
        return out
    }

    // MARK: Words that could have been meant

    /// What is different: nothing but an apostrophe, only letters beside the right ones, or more.
    enum Change: Int { case plain, beside, more }
    struct Found { var id: Int, cost: Float, change: Change }

    /// Walks the tree of words, letting go of a branch once it has cost more than a word could make up for.
    func meant(_ typed: [UInt8], _ touches: [Touch?]) -> [Found] {
        let n = typed.count
        guard n > 0, n <= 24 else { return [] }
        let limit: Float = n <= 2 ? 5 : n == 3 ? 7 : n == 4 ? 9.5 : n <= 7 ? 12 : 15
        var found = [Int: (Float, Change)](), top = Float.infinity

        func done(_ node: Int, _ cost: Float, _ plain: Change) {
            let id = file.wordAt[node]
            guard id != WordFile.none else { return }
            let i = Int(id)
            if cost < found[i]?.0 ?? .infinity { found[i] = (cost, plain) }
            top = min(top, cost - file.alone(i))
        }
        func walk(_ node: Int, _ i: Int, _ cost: Float, _ plain: Change, _ last: UInt8) {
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
                    else {
                        let s = slip(typed[i], touches[i], c)
                        walk(k, i + 1, cost + s + (i == 0 ? w.firstLetter : 0), plain != .more && s < 3 && touches[i] != nil ? .beside : .more, c)
                    }
                    if i + 1 < n, typed[i + 1] == c, typed[i] != c, let k2 = file.child(k, typed[i]) {
                        walk(k2, i + 2, cost + w.swapped + (i == 0 ? 0.6 : 0), .more, typed[i])
                    }
                }
                // a letter that was left out
                walk(k, i, cost + (c == last ? w.missingDouble : w.missing) + (i == 0 ? w.firstGone : 0), .more, c)
            }
            // a letter too many
            if i < n {
                var c = w.extra
                if i > 0, typed[i] == typed[i - 1] { c = w.extraDouble }
                else if typed[i] == 39 { c = w.apostrophe }
                else if (i > 0 && beside(typed[i], typed[i - 1])) || (i + 1 < n && beside(typed[i], typed[i + 1])) { c = w.extraBeside }
                walk(node, i + 1, cost + c + (i == 0 ? w.firstGone : 0), .more, last)
            }
        }
        walk(0, 0, 0, .plain, 0)
        return found.map { Found(id: $0.key, cost: $0.value.0, change: $0.value.1) }
    }

    /// The same for one word that no list has: what it would cost to have meant it.
    private func cost(_ typed: [UInt8], _ touches: [Touch?], _ word: [UInt8]) -> Float {
        let n = typed.count, m = word.count
        if abs(n - m) > 2 { return .infinity }
        var d = [[Float]](repeating: [Float](repeating: .infinity, count: m + 1), count: n + 1); d[0][0] = 0
        for i in 0...n { for j in 0...m {
            if i > 0, j > 0 { d[i][j] = min(d[i][j], d[i - 1][j - 1] + (typed[i - 1] == word[j - 1] ? 0 : slip(typed[i - 1], touches[i - 1], word[j - 1]) + (i == 1 ? w.firstLetter : 0))) }
            if j > 0 { d[i][j] = min(d[i][j], d[i][j - 1] + (j > 1 && word[j - 1] == word[j - 2] ? w.missingDouble : w.missing)) }
            if i > 0 { d[i][j] = min(d[i][j], d[i - 1][j] + (i > 1 && typed[i - 1] == typed[i - 2] ? w.extraDouble : w.extra)) }
            if i > 1, j > 1, typed[i - 1] == word[j - 2], typed[i - 2] == word[j - 1] { d[i][j] = min(d[i][j], d[i - 2][j - 2] + w.swapped) }
        } }
        return d[n][m]
    }

    private func beside(_ a: UInt8, _ b: UInt8) -> Bool {
        guard a != b, let p = Self.place[a], let q = Self.place[b] else { return false }
        return abs(p.x - q.x) <= 1.01 && abs(p.y - q.y) <= 1.01
    }

    // MARK: The decision

    /// `before`: the words of this message before the one being typed. `fresh`: it starts a sentence.
    /// `named`: the person pressed shift for it. Not known: every capital that doesn't start a sentence.
    /// `next`: the word that came after it, when it is looked at once more.
    public func look(_ typed: String, before: [String], fresh: Bool, touches: [Touch?] = [], named: Bool? = nil, next: String? = nil) -> Look {
        var out = Look(typed: typed)
        let lower = typed.lowercased().replacingOccurrences(of: "\u{2019}", with: "'")
        guard !lower.isEmpty else {
            out.others = self.next(before: before, fresh: fresh)
            return out
        }
        if let long = owner.phrase(lower) ?? owner.shortcuts[lower] { out.fix = long; out.isPhrase = true; return out }
        let bytes = Array(lower.utf8)
        let plain = bytes.allSatisfy { (97...122).contains($0) || (48...57).contains($0) || $0 == 39 }
        guard plain, bytes.count <= 24, bytes.contains(where: { $0 > 57 }) else { return out }

        let (b, e) = context(before, fresh)
        let z = language(before + (next.map { [$0] } ?? []))
        let en = -log(1 + exp(z)), fr = -log(1 + exp(-z))
        let then = next.flatMap { file.id($0.lowercased()) }
        if next != nil, then == nil { return out }
        // how well the next word goes after this one; after a word nobody knows it is as likely as anywhere
        func goesOn(_ id: Int?) -> Float { then.map { id == nil ? log(0.35) + file.alone($0) : file.logp($0, after: id, b) } ?? 0 }
        let mine = owner.following(fresh ? "^" : before.last)
        func likely(_ id: Int) -> Float { owner.likely(file.shown(id).lowercased(), file.logp(id, after: b, e), after: mine?.0, mine?.1 ?? 0) }
        let at = touches.count == bytes.count ? touches : [Touch?](repeating: nil, count: bytes.count)
        let own = file.id(lower), number = bytes.contains { $0 < 58 && $0 != 39 }

        // everything it could be, the best first
        var could = [(text: String, score: Float, change: Change, id: Int)]()
        for f in meant(bytes, at) where f.id != own {
            let n = file.length(f.id)
            // mazzika isn't masks: nobody hits two letters too many
            if n + 2 <= bytes.count, f.change != .plain { continue }
            // pf is a slip, but not for PC
            if n < 4, f.change != .plain, file.has(f.id, WordFile.Flag.proper), n > 1, file.shown(f.id).utf8.allSatisfy({ $0 < 97 }) { continue }
            could.append((file.shown(f.id), en - f.cost + likely(f.id) + goesOn(f.id), f.change, f.id))
        }
        if bytes.count >= 4, own == nil { could += apart(bytes, b, e).map { ($0.text, $0.score + en + goesOn(nil), .more, -1) } }
        if own == nil, bytes.count > 2, next == nil {
            for (word, n) in owner.added where word != lower {
                let c = cost(bytes, at, Array(word.utf8))
                if c < (bytes.count < 5 ? 5 : 9) { could.append((owner.written(word) ?? word, -8.5 + log(Float(min(n + 1, 40))) - c + goesOn(nil), .more, -2)) }
            }
        }
        could.sort { $0.score > $1.score }

        // what was typed, taken as it is
        var asEnglish = en + file.letters(lower, franko: false) - w.name + goesOn(nil)
        if let own { asEnglish = max(asEnglish, en + max(likely(own), -13.5) + goesOn(own)) }
        let stays = log(exp(asEnglish) + exp(fr + franko(lower) + goesOn(nil)))

        if let first = could.first, mayChange(typed, lower, bytes, at, z, own) {
            // in the middle of Franko an English word has to be all the clearer
            var need = (own == nil ? w.margin : first.change == .plain ? w.realWord : w.other) + max(0, z) * 0.6 + (next == nil ? 0 : w.back)
            if number { need += slippedUp(bytes, at) ? 1 : w.digit }
            if z < 1, Self.classics.contains(lower) { need -= 2.5 }
            // sokhn, khod: hardly any English word has it
            if lower.contains("kh") { need += 2.5 }
            // a capital in the middle of a sentence was asked for: a name
            if own == nil, typed.first!.isUppercase { need += named ?? !fresh ? 6 : 0.4 }
            let allowed = first.id < 0 || (file.has(first.id, WordFile.Flag.target) && !file.has(first.id, WordFile.Flag.rude))
            // an English word is only changed for its apostrophe, or when the finger was nearly on the right one
            let kind = own == nil || first.change == .plain || first.change == .beside && bytes.count > 1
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
    private func mayChange(_ typed: String, _ lower: String, _ bytes: [UInt8], _ at: [Touch?], _ z: Float, _ own: Int?) -> Bool {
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
        if own == nil, lower.hasSuffix("'s") || lower.hasSuffix("'") && file.id(lower.dropLast(2) + "'t") == nil { return false }
        if blind { return !bytes.contains { $0 < 58 && $0 != 39 } }
        // Franko that is known, or sounds like it
        if let t = file.frankoTier(lower), t < 4 || bytes.count > 3 { return false }
        if let t = file.soundTier(lower), own == nil, t < 4 ? z > -2.6 : z > -0.6 { return false }
        // 3ndk, 2oltlo: a number at the start or two of them, and it is Franko
        let digits = lower.filter(\.isNumber)
        if !digits.isEmpty, slippedUp(bytes, at) { return z < 0 }
        if !digits.isEmpty, digits.count > 1 || lower.first!.isNumber || lower.last!.isNumber || z > -0.5 { return false }
        return true
    }

    /// 2ith: every number in it was hit at its lower edge, where w, e and r begin.
    private func slippedUp(_ bytes: [UInt8], _ at: [Touch?]) -> Bool {
        zip(bytes, at).allSatisfy { b, t in b > 57 || b == 39 || (t.map { $0.y - (owner.lean[b]?.y ?? 0) > -0.8 } ?? false) }
    }

    /// The word before the one just finished, now that it is known what follows: the right one, or nil.
    func again(_ word: String, before: [String], fresh: Bool, touches: [Touch?], named: Bool, next: String) -> String? {
        let l = look(word, before: before, fresh: fresh, touches: touches, named: named, next: next)
        return l.isPhrase ? nil : l.fix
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

    /// The letters that were meant, and where the finger went for them: only from words that are certain.
    func learnFingers(_ word: String, _ touches: [Touch?]) {
        let lower = word.lowercased()
        if file.id(lower) != nil || file.frankoTier(lower) != nil { owner.touched(Array(lower.utf8), touches) }
    }

    /// A correction was taken back: this word is never corrected again.
    public func undone(_ word: String) { owner.keep(word) }
    /// The correction was deleted: this word is left alone from now on, without being offered as a word.
    func refuse(_ word: String) { owner.refuse(word) }
}
