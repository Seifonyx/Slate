import Foundation

/// A line as a hurried finger draws it: it misses the middle of each key, cuts the corners and trembles.
func drawn(_ word: String, _ rng: inout SystemRandomNumberGenerator2, care: Float = 1) -> [Touch] {
    let stops = Swipe.stops(word).map { Brain.place[$0]! }
    guard stops.count > 1 else { return [] }
    func bell() -> Float { (0..<6).reduce(Float(0)) { s, _ in s + Float.random(in: -1...1, using: &rng) } / 1.414 }
    let hit = stops.map { Touch(x: $0.x + bell() * 0.24 * care, y: $0.y + bell() * 0.2 * care) }
    var p = [Touch]()
    for i in 1..<hit.count {
        let n = max(3, Int(hypot(hit[i].x - hit[i - 1].x, hit[i].y - hit[i - 1].y) * 4))
        for k in 0..<n { let t = Float(k) / Float(n); p.append(Touch(x: hit[i - 1].x + (hit[i].x - hit[i - 1].x) * t, y: hit[i - 1].y + (hit[i].y - hit[i - 1].y) * t)) }
    }
    p.append(hit[hit.count - 1])
    // the corners
    for _ in 0..<3 { var q = p; for i in 1..<max(1, p.count - 1) { q[i] = Touch(x: (p[i - 1].x + p[i].x * 2 + p[i + 1].x) / 4, y: (p[i - 1].y + p[i].y * 2 + p[i + 1].y) / 4) }; p = q }
    return p.map { Touch(x: $0.x + bell() * 0.03, y: $0.y + bell() * 0.03) }
}

func swipingChecks() {
    if let v = ProcessInfo.processInfo.environment["PER"], let f = Float(v) { Swipe.perLetter = f }
    var rng = SystemRandomNumberGenerator2(seed: 11)
    let b = brain(), t0 = Date(); b.warmUp()
    let warm = Date().timeIntervalSince(t0)
    var slow = 0.0
    func run(_ name: String, _ sentences: [String], _ need: Double, _ needTop: Double) {
        var right = 0, near = 0, all = 0, bad = [String]()
        for s in sentences {
            var before = [String]()
            for w0 in words(s) {
                let w = w0.lowercased().replacingOccurrences(of: "\u{2019}", with: "'")
                defer { before.append(w0) }
                let path = drawn(w, &rng)
                guard path.count > 1, file.id(w) != nil || file.frankoTier(w).map({ $0 < 4 }) == true else { continue }
                all += 1
                let t = Date(), got = b.swiped(path, before: before, fresh: before.isEmpty).map { $0.lowercased() }
                slow = max(slow, Date().timeIntervalSince(t))
                if got.first == w { right += 1 } else if bad.count < 40 { bad.append("\(got.first ?? "-")?\(w)") }
                if got.contains(w) { near += 1 }
            }
        }
        if verbose { say("  wrong: " + bad.joined(separator: ", ")) }
        verdict("Swiping \(name)", right, all, atLeast: need)
        verdict("Swiping \(name), with the bar", near, all, atLeast: needTop)
    }
    if let held = try? String(contentsOfFile: here + "/../downloads/held.txt", encoding: .utf8) {
        run("English", held.split(separator: "\n").enumerated().filter { $0.offset % 40 == 3 }.map { String($0.element) }, 0.88, 0.95)
    }
    run("Franko", lines("franko-chats.txt"), 0.75, 0.88)
    // common words on their own, many times: none of them may be a lottery
    var weak = [String]()
    for w in ["thanks", "hello", "good", "morning", "tomorrow", "because", "what", "please", "sorry", "yes", "ana", "enta", "3ayez", "delwa2ty", "keda", "yalla"] {
        var n = 0, wrong = [String: Int]()
        for _ in 0..<25 { let g = b.swiped(drawn(w, &rng), before: [], fresh: true).first?.lowercased() ?? "-"; if g == w { n += 1 } else { wrong[g, default: 0] += 1 } }
        if verbose, n < 25 { say("  \(w) \(n)/25 \(wrong)") }
        if n < 20 { weak.append("\(w) \(n)/25 \(wrong.sorted { $0.value > $1.value }.prefix(4).map { "\($0.key)×\($0.value)" }.joined(separator: " "))") }
    }
    if !weak.isEmpty { say("  weak: " + weak.joined(separator: "; ")) }
    verdict("Swiping common words", 16 - weak.count, 16, atLeast: 0.85)
    say("  made ready in \(Int(warm * 1000)) ms, the slowest swipe took \(String(format: "%.1f", slow * 1000)) ms")
}
