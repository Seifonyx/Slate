import Foundation

// People who type whole messages, the way it goes on a phone: every finger lands a little off, always to the same side, and
// letters go missing or change places. Everything goes through Typist, so what it learns on the way counts too.
//   tests <folder> people [en|fr] [tune|judge] [part of parts] [weight=value ...]

struct Person {
    var rng: SystemRandomNumberGenerator2, lean = [UInt8: Touch](), sure: Float = 0.21
    init(_ seed: UInt64) {
        rng = SystemRandomNumberGenerator2(seed: seed &* 7919 &+ 11)
        let x = Float.random(in: -0.13...0.13, using: &rng), y = Float.random(in: -0.04...0.16, using: &rng)
        for c in Brain.place.keys.sorted() { lean[c] = Touch(x: x + Float.random(in: -0.07...0.07, using: &rng), y: y + Float.random(in: -0.07...0.07, using: &rng)) }
    }
    mutating func bell() -> Float { sqrt(-2 * log(Float.random(in: 1e-6..<1, using: &rng))) * cos(2 * .pi * Float.random(in: 0..<1, using: &rng)) }
    /// Where the finger lands for this letter.
    mutating func aim(_ c: UInt8) -> Touch? {
        guard let p = Brain.place[c], let l = lean[c] else { return nil }
        return Touch(x: p.x + l.x + bell() * sure, y: p.y + l.y + bell() * sure * 0.95)
    }
    /// The letters in the order they are hit.
    mutating func letters(_ w: String) -> [UInt8] {
        var c = Array(w.utf8), i = 0
        while i < c.count {
            let r = Float.random(in: 0..<1, using: &rng)
            if r < 0.005, c.count > 2 { c.remove(at: i); continue }
            if r < 0.011, i + 1 < c.count { c.swapAt(i, i + 1); i += 2; continue }
            if r < 0.015 { c.insert(c[i], at: i); i += 2; continue }
            i += 1
        }
        return c
    }
}

/// The key under the finger, as the keyboard finds it.
func hit(_ t: Touch, _ keys: Keys, _ lean: [UInt8: Touch] = [:], _ odds: [UInt8: Float]? = nil) -> UInt8? {
    let q = keys.cells.first { $0.row == 1 }!
    let x = Double(t.x) * keys.unit + q.midX, y = Double(t.y) * q.h + q.midY
    if case .text(let s) = keys.cells[keys.at(x, y, leaning: lean, odds: odds)].key { return s.utf8.first }
    if case .space = keys.cells[keys.at(x, y, leaning: lean, odds: odds)].key { return 32 }
    return nil
}

/// How many of the wanted words are there, in their order.
func same(_ a: [String], _ b: [String]) -> Int {
    var row = [Int](repeating: 0, count: b.count + 1)
    for x in a { var d = 0; for j in 0..<b.count { let up = row[j + 1]; row[j + 1] = x == b[j] ? d + 1 : max(up, row[j]); d = up } }
    return row[b.count]
}

func peopleChecks(_ arguments: [String]) {
    let franko = arguments.contains("fr"), tune = arguments.contains("tune")
    let part = arguments.first { $0.contains("/") && $0.first!.isNumber }.map { $0.split(separator: "/").map { Int($0)! } } ?? [0, 1]
    var w = Brain.Weights()
    for a in arguments { let p = a.split(separator: "="); if p.count == 2, let k = Brain.Weights.names[String(p[0])], let v = Float(p[1]) { w[keyPath: k] = v } }
    let clean = { (s: String) in words(s.lowercased().replacingOccurrences(of: "\u{2019}", with: "'")) }
    var messages = [[String]]()
    if franko { for _ in 0..<(tune ? 6 : 12) { messages += lines("franko-chats.txt").map(clean) } }
    else {
        guard let held = try? String(contentsOfFile: here + "/../downloads/held.txt", encoding: .utf8) else { return }
        messages = held.split(separator: "\n").enumerated().filter { $0.offset % 2 == (tune ? 0 : 1) && $0.offset % 5 < 2 }.map { clean(String($0.element)) }
            .filter { $0.allSatisfy { $0.utf8.allSatisfy { ($0 > 96 && $0 < 123) || $0 == 39 } && file.id($0) != nil } }
    }
    let keys = Keys(symbols: false, width: 390, height: 240, globe: false)
    let plainKeys = arguments.contains("plainkeys")
    var missed = 0, all = 0, slips = 0, wrong = 0, hurt = 0, english = 0, bad = [String: Int](), slow = 0.0, looks = 0
    let each = 60  // messages from one person
    for who in stride(from: part[0] * each, to: messages.count, by: part[1] * each) {
        var person = Person(UInt64(who + (tune ? 1 : 500_001)))
        let b = brain(); b.w = w
        let t = Typist(brain: b), page = Paper(); t.page = page
        for m in messages[who..<min(messages.count, who + each)] {
            page.before = ""; t.opened()
            var typed = [String](), seen = [String]()
            for want in m {
                var got = "", raw = ""
                for c in person.letters(want) {
                    let at = person.aim(c), t0 = Date()
                    let k = c == 39 ? 39 : at.flatMap { hit($0, keys, b.owner.lean, plainKeys ? nil : t.odds) } ?? c, s = String(UnicodeScalar(k))
                    raw += String(UnicodeScalar(c == 39 ? 39 : at.flatMap { hit($0, keys) } ?? c))
                    if k == 32 { t.space(now: .distantPast) } else { t.type(s, touch: at) }; slow = max(slow, Date().timeIntervalSince(t0)); looks += 1; got += s
                }
                typed.append(raw); seen.append(got); t.space(now: .distantPast)
            }
            let now = clean(page.before)
            all += m.count; missed += m.count - same(m, seen); slips += m.count - same(m, typed); wrong += m.count - same(m, now)
            if now.count == m.count { for i in m.indices where now[i] != m[i] {
                if seen[i] == m[i] { hurt += 1; bad["RIGHT \(m[i])>\(now[i])", default: 0] += 1 } else { if now[i] != seen[i] { english += 1 }; bad["\(seen[i])>\(now[i] == seen[i] ? "-" : now[i])?\(m[i])", default: 0] += 1 }
            } }
        }
    }
    if verbose { say("  " + bad.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.prefix(90).map(\.key).joined(separator: ", ")) }
    if arguments.contains("check") {
        if hurt > 0 { failed = true; say("  Franko that was typed right was changed -- FAIL: " + bad.keys.filter { $0.hasPrefix("RIGHT") }.joined(separator: ", ")) }
        verdict("Franko with sloppy fingers, slips avoided", slips - wrong, slips, atLeast: 0.35)
        return
    }
    say("PEOPLE \(all) \(slips) \(wrong) \(hurt) \(english) \(Int(slow * 1e6)) \(missed)")
}
