import Foundation

// The autocorrect on whole messages, on any computer with Swift: see Engine/test.sh.
let here = CommandLine.arguments[1]
let file = WordFile(path: here + "/Resources/words.bin")!
var failed = false
func say(_ s: String) { print(s) }
func verdict(_ name: String, _ right: Int, _ all: Int, atLeast: Double) {
    let share = all == 0 ? 0 : Double(right) / Double(all)
    if share < atLeast { failed = true }
    say("\(name) checks: \(right) of \(all) right (\(String(format: "%.1f", share * 100))%, needs \(String(format: "%.1f", atLeast * 100))%) -- \(share < atLeast ? "FAIL" : "PASS")")
}
func lines(_ name: String) -> [String] {
    try! String(contentsOfFile: here + "/Tests/" + name, encoding: .utf8).split(separator: "\n").map(String.init).filter { !$0.hasPrefix("#") && !$0.isEmpty }
}
func words(_ s: String) -> [String] { s.split(separator: " ").map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ".,!?\"")) }.filter { !$0.isEmpty } }
func brain() -> Brain { Brain(file: file, owner: Owner(url: nil)) }
let verbose = CommandLine.arguments.contains("-v")

let part = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : ""
func wanted(_ p: String) -> Bool { part.isEmpty || part == p }

// 1. Franko stays as it is, word by word, as in a chat
if wanted("franko") {
    var right = 0, all = 0, bad = [String]()
    for l in lines("franko-chats.txt") {
        var before = [String]()
        for w in words(l) {
            all += 1
            if let f = brain().look(w, before: before, fresh: before.isEmpty).fix { bad.append("\(w)>\(f)") } else { right += 1 }
            before.append(w)
        }
    }
    if !bad.isEmpty { say("  changed: " + bad.joined(separator: ", ")) }
    verdict("Franko stays", right, all, atLeast: 1)
}
// 2. the same words all alone, with nothing around them that says Franko
if wanted("franko") {
    var right = 0, all = 0, bad = [String]()
    for w in Set(lines("franko-chats.txt").flatMap(words)).sorted() {
        all += 1
        if let f = brain().look(w, before: [], fresh: false).fix { bad.append("\(w)>\(f)") } else { right += 1 }
    }
    if !bad.isEmpty { say("  changed: " + bad.joined(separator: ", ")) }
    verdict("Franko alone", right, all, atLeast: 0.97)
}
// and words of Franko it has never met: every word of franko.txt and of the chats, as if there were no list
if wanted("blind") {
    let b = brain(); b.blind = true
    var right = 0, all = 0, bad = [String]()
    for (i, w) in Set(file.frankoWords.map(\.word) + lines("franko-chats.txt").flatMap(words)).sorted().enumerated() where !w.contains(where: \.isNumber) {
        all += 1
        if let f = b.look(w, before: i % 2 == 0 ? ["ana", "msh"] : ["howa", "3ayez"], fresh: false).fix { bad.append("\(w)>\(f)") } else { right += 1 }
    }
    if !bad.isEmpty { say("  changed: " + bad.prefix(120).joined(separator: ", ")) }
    verdict("Franko never seen before", right, all, atLeast: 0.95)
}
// 3. and 4. typos, in English and inside Franko
if wanted("typos") { for (name, list, need) in [("English typos", "english-typos.txt", 0.85), ("Typos inside Franko", "mixed.txt", 0.8)] {
    var right = 0, all = 0, bad = [String](), wrong = 0, others = 0
    for l in lines(list) {
        var before = [String](), rest = Substring(l)
        while !rest.isEmpty {
            rest = rest.drop { $0 == " " }
            if rest.first == "[" {
                let end = rest.firstIndex(of: "]")!, p = rest[rest.index(after: rest.startIndex)..<end].split(separator: ">").map(String.init)
                rest = rest[rest.index(after: end)...]
                let look = brain().look(p[0], before: before, fresh: before.isEmpty), f = look.fix ?? p[0]
                all += 1
                if f.lowercased() == p[1].lowercased() { right += 1 } else { bad.append("\(p[0])>\(f)?\(p[1]) [\(look.others.joined(separator: " "))]"); if look.fix != nil { others += 1 } }
                before += p[1].split(separator: " ").map(String.init)
            } else {
                let w = String(rest.prefix { $0 != " " }); rest = rest.dropFirst(w.count)
                if w.isEmpty { continue }
                if let f = brain().look(w, before: before, fresh: before.isEmpty).fix, f.lowercased() != w { wrong += 1; bad.append("CHANGED \(w)>\(f)") }
                before.append(w)
            }
        }
    }
    if !bad.isEmpty { say("  \(others) into another word, \(wrong) right ones changed: " + bad.joined(separator: ", ")) }
    if wrong > 0 { failed = true; say("  a word that was right was changed -- FAIL") }
    verdict(name, right, all, atLeast: need)
} }
// 5. real English sentences: as they are, and with slips of the finger made up by a model that isn't the keyboard's
if wanted("english"), let held = try? String(contentsOfFile: here + "/../downloads/held.txt", encoding: .utf8) {
    var rng = SystemRandomNumberGenerator2(seed: 7)
    var all = 0, kept = 0, typos = 0, fixed = 0, into = 0, bad = [String: Int](), miss = [String](), slow = 0.0, looks = 0
    let sentences = held.split(separator: "\n").enumerated().filter { $0.offset % 12 == 0 }.map(\.element)
    for s in sentences {
        var before = [String]()
        for w0 in words(String(s)) {
            let w = w0.replacingOccurrences(of: "\u{2019}", with: "'")
            guard w.utf8.allSatisfy({ ($0 | 32) > 96 && ($0 | 32) < 123 || $0 == 39 }) else { before.append(w); continue }
            all += 1
            let t0 = Date()
            let f = brain().look(w, before: before, fresh: before.isEmpty).fix
            let dt = Date().timeIntervalSince(t0); slow = max(slow, dt); looks += 1
            if f == nil || f == w { kept += 1 } else { bad["\(w)>\(f!)", default: 0] += 1 }
            if w.count >= 3, w == w.lowercased(), file.id(w) != nil, Float.random(in: 0..<1, using: &rng) < 0.25 {
                let (t, touch) = slip(w, &rng)
                if t != w, file.id(t) == nil {
                    typos += 1
                    let g = brain().look(t, before: before, fresh: before.isEmpty, touches: touch).fix
                    if g?.lowercased() == w { fixed += 1 } else { if g != nil { into += 1 }; if miss.count < 60 { miss.append("\(t)>\(g ?? "-")?\(w)") } }
                }
            }
            before.append(w)
        }
    }
    if verbose { say("  changed: " + bad.sorted { $0.value > $1.value }.prefix(50).map { "\($0.key)×\($0.value)" }.joined(separator: ", ")); say("  missed: " + miss.joined(separator: ", ")) }
    verdict("Right English stays", kept, all, atLeast: 0.995)
    verdict("Slips of the finger", fixed, typos, atLeast: 0.8)
    say("  \(into) of them became another word; the slowest look took \(String(format: "%.1f", slow * 1000)) ms of \(looks)")
}
if wanted("fingers") { peopleChecks(["fr", "check"]) }
if part == "people" { peopleChecks(CommandLine.arguments) }
if wanted("typing") { typingChecks() }
if wanted("swiping") { swipingChecks() }
exit(failed ? 1 : 0)

struct SystemRandomNumberGenerator2: RandomNumberGenerator {
    var s: UInt64
    init(seed: UInt64) { s = seed }
    mutating func next() -> UInt64 { s &+= 0x9E37_79B9_7F4A_7C15; var z = s; z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9; z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB; return z ^ (z >> 31) }
}
/// One mistake, and a finger that never lands quite in the middle of a key.
func slip(_ w: String, _ rng: inout SystemRandomNumberGenerator2) -> (String, [Touch?]) {
    var c = Array(w.utf8), at = [Touch?]()
    let kind = Int.random(in: 0..<100, using: &rng), i = Int.random(in: 0..<c.count, using: &rng)
    func near(_ x: Float, _ y: Float) -> UInt8 {
        Brain.place.filter { $0.key > 57 }.min { hypot($0.value.x - x, $0.value.y - y) < hypot($1.value.x - x, $1.value.y - y) }!.key
    }
    var hit: Touch?
    switch kind {
    case 0..<60:  // beside the key, just over its edge
        guard let p = Brain.place[c[i]] else { return (w, []) }
        let a = Float.random(in: 0..<(2 * .pi), using: &rng), r = Float.random(in: 0.55..<0.95, using: &rng)
        hit = Touch(x: p.x + cos(a) * r, y: p.y + sin(a) * r * 0.8); c[i] = near(hit!.x, hit!.y)
    case 60..<75: if i + 1 < c.count { c.swapAt(i, i + 1) }
    case 75..<88: c.remove(at: i)
    case 88..<94: c.insert(c[i], at: i)
    default: c.insert("abcdefghijklmnopqrstuvwxyz".utf8.randomElement(using: &rng)!, at: i)
    }
    for (k, b) in c.enumerated() {
        if k == i, let h = hit { at.append(h); continue }
        let p = Brain.place[b]
        at.append(p.map { Touch(x: $0.x + Float.random(in: -0.25...0.25, using: &rng), y: $0.y + Float.random(in: -0.25...0.25, using: &rng)) })
    }
    return (String(decoding: c, as: UTF8.self), at)
}
